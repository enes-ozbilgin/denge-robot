import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../vision/aruco_tracker.dart';

/// Kare başına çağrılır: bulunan işaretler, görüntü boyutu (sensör yönünde)
/// ve görünüm açıldığından beri geçen süre (monoton).
typedef MarkerCallback = void Function(
  List<Marker> markers,
  Size image,
  Duration now,
);

/// Arka kamera önizlemesi + canlı ArUco tespiti + işaret çerçeveleri.
/// Kalibrasyon ve Test ekranları ortak kullanır; yalnız açık sekmede yaşar,
/// kapanınca kamerayı bırakır.
class CameraView extends StatefulWidget {
  const CameraView({super.key, required this.onMarkers});

  final MarkerCallback onMarkers;

  @override
  State<CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<CameraView> {
  CameraController? _cam;
  ArucoTracker? _tracker;
  final _clock = Stopwatch()..start();
  bool _busy = false, _disposed = false;
  String? _error;
  List<Marker> _markers = const [];
  Size _image = Size.zero;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final cams = await availableCameras();
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final cam = _cam = CameraController(
        back,
        ResolutionPreset.medium, // 720×480: ArUco için yeterli, hızlı
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420, // planes[0] = Y (gri ton)
      );
      await cam.initialize();
      if (_disposed) return;
      _tracker = ArucoTracker();
      await cam.startImageStream(_onFrame);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = 'Kamera açılamadı: $e');
    }
  }

  Future<void> _onFrame(CameraImage img) async {
    if (_busy || _disposed) return; // önceki kare bitmeden yenisi alınmaz
    _busy = true;
    try {
      final y = img.planes.first;
      final found = await _tracker!.detect(
        y.bytes,
        width: img.width,
        height: img.height,
        stride: y.bytesPerRow,
      );
      if (_disposed) return;
      final size = Size(img.width.toDouble(), img.height.toDouble());
      widget.onMarkers(found, size, _clock.elapsed);
      setState(() {
        _markers = found;
        _image = size;
      });
    } finally {
      _busy = false;
      // Görünüm, tespit sürerken kapandıysa dedektörü şimdi bırak.
      if (_disposed) _tracker?.dispose();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cam?.dispose();
    if (!_busy) _tracker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => switch ((_error, _cam)) {
    (final String e, _) => Center(
      child: Padding(padding: const EdgeInsets.all(24), child: Text(e)),
    ),
    (_, final CameraController c) when c.value.isInitialized => AspectRatio(
      aspectRatio: 1 / c.value.aspectRatio,
      child: Stack(
        fit: .expand,
        children: [
          CameraPreview(c),
          CustomPaint(
            painter: _MarkerPainter(
              _markers,
              _image,
              c.description.sensorOrientation,
            ),
          ),
        ],
      ),
    ),
    _ => const Center(child: Text('Kamera açılıyor…')),
  };
}

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.markers, this.image, this.sensorOrientation);

  final List<Marker> markers;
  final Size image;
  final int sensorOrientation;

  @override
  void paint(Canvas canvas, Size size) {
    if (image.isEmpty) return;
    final stroke = Paint()
      ..style = .stroke
      ..strokeWidth = 4
      ..color = Colors.greenAccent;
    for (final m in markers) {
      final pts = [
        for (final c in m.corners)
          toPortrait(
            c,
            image,
            sensorOrientation,
          ).scale(size.width, size.height),
      ];
      canvas.drawPath(Path()..addPolygon(pts, true), stroke);
      TextPainter(
          text: TextSpan(
            text: ' ID ${m.id} ',
            style: const TextStyle(
              color: Colors.black,
              backgroundColor: Colors.greenAccent,
              fontSize: 18,
            ),
          ),
          textDirection: .ltr,
        )
        ..layout()
        ..paint(canvas, pts.first)
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_MarkerPainter old) => true;
}
