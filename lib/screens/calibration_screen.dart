import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../vision/aruco_tracker.dart';

/// Sahne kontrolü: canlı kamera + ArUco tespiti + fps.
/// T2 denemesi; T6 metre cinsinden konumu ekler.
class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({super.key});

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  CameraController? _cam;
  ArucoTracker? _tracker;
  final _fps = FpsCounter();
  final _clock = Stopwatch()..start();
  bool _busy = false, _disposed = false;
  String? _error;

  List<Marker> _markers = const [];
  Size _image = Size.zero;
  int _fpsNow = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final cam = _cam = CameraController(
        back,
        ResolutionPreset.medium, // ~640×480: ArUco için yeterli, hızlı
        enableAudio: false,
        imageFormatGroup:
            ImageFormatGroup.yuv420, // Android + iOS: planes[0] = Y (gri ton)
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
      setState(() {
        _markers = found;
        _image = Size(img.width.toDouble(), img.height.toDouble());
        _fpsNow = _fps.tick(_clock.elapsed);
      });
    } finally {
      _busy = false;
      // Ekran, tespit sürerken kapandıysa dedektörü şimdi bırak (yerel iş bitti).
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
  Widget build(BuildContext context) {
    final cam = _cam;
    return Scaffold(
      appBar: AppBar(title: const Text('Sahne Kalibrasyonu')),
      body: switch ((_error, cam)) {
        (final String e, _) => Center(
          child: Padding(padding: const EdgeInsets.all(24), child: Text(e)),
        ),
        (_, final CameraController c) when c.value.isInitialized => Column(
          children: [
            AspectRatio(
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
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Görülen ID: ${_markers.isEmpty ? '—' : (_markers.map((m) => m.id).toList()..sort()).join(', ')}\n'
                'Analiz: $_fpsNow fps · ${_image.width.toInt()}×${_image.height.toInt()}',
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: .center,
              ),
            ),
          ],
        ),
        _ => const Center(child: Text('Kamera açılıyor…')),
      },
    );
  }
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
