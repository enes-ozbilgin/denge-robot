import 'dart:typed_data';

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
  State<CameraView> createState() => CameraViewState();
}

/// Test ekranı `GlobalKey<CameraViewState>` ile kaydı yönetir.
class CameraViewState extends State<CameraView> {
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

  /// Görünüm açıldığından beri geçen süre (işaret geri çağrısındaki `now` ile aynı saat).
  Duration get now => _clock.elapsed;

  /// Kare analizi sürerken video kaydını başlatır. Cihaz desteklemezse false
  /// (analiz sürer; çağıran JPEG yedeğine geçer).
  ///
  /// Sıra önemli (camera_android_camerax 0.7): `onAvailable` verilmezse eklenti
  /// kare analizini kapatır; kendi akışımız açıkken verilirse eklenti ikinci bir
  /// akış kurar, eskisini kapatmak analizi de durdurur. Bu yüzden önce kendi
  /// akışımız kapanır, analiz kaydın akışından sürer.
  Future<bool> startRecording() async {
    final cam = _cam;
    if (cam == null || !cam.value.isInitialized || cam.value.isRecordingVideo) {
      return false;
    }
    try {
      if (cam.value.isStreamingImages) await cam.stopImageStream();
      await cam.startVideoRecording(onAvailable: _onFrame);
      return true;
    } catch (_) {
      if (!cam.value.isStreamingImages && !_disposed) {
        await cam.startImageStream(_onFrame);
      }
      return false;
    }
  }

  /// Kaydı bitirir, geçici video dosyasının yolunu döndürür; analiz kendi
  /// akışımızla sürer.
  Future<String?> stopRecording() async {
    final cam = _cam;
    if (cam == null || !cam.value.isRecordingVideo) return null;
    try {
      return (await cam.stopVideoRecording()).path;
    } finally {
      if (!cam.value.isStreamingImages && !_disposed) {
        await cam.startImageStream(_onFrame);
      }
    }
  }

  /// Son analiz edilen karenin JPEG'i (video yoksa yedek kanıt).
  /// İşaret geri çağrısının içinden çağrılmalı (kare tamponu o an sabit).
  Uint8List? snapshotJpeg() => _tracker?.encodeJpeg();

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
