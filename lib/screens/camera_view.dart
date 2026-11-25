import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../ui/theme.dart';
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
  const CameraView({
    super.key,
    required this.onMarkers,
    this.overlay = const [],
  });

  final MarkerCallback onMarkers;

  /// Önizlemenin üstüne konan HUD çipleri (görüntü alanına hizalı).
  final List<Widget> overlay;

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
      // Uygulama dikey kilitli: video da hep dikey kaydedilsin (kilitsiz,
      // kaydın başladığı andaki sensör yönünü alır; telefon eğikse yatay).
      await cam.lockCaptureOrientation(DeviceOrientation.portraitUp);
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
  Widget build(BuildContext context) {
    final cam = _cam;
    final ready = _error == null && cam != null && cam.value.isInitialized;
    final view = ColoredBox(
      color: AppColors.cameraBg,
      child: Center(child: _content()),
    );
    if (ready || widget.overlay.isEmpty) return view;
    // Kamera açılamasa da HUD (bağlantı, telemetri) görünsün: alanın üstüne.
    return Stack(fit: .expand, children: [view, ...widget.overlay]);
  }

  Widget _content() => switch ((_error, _cam)) {
    (final String e, _) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.videocam_off_rounded,
            size: 40,
            color: AppColors.text2,
          ),
          const SizedBox(height: 12),
          Text(
            e,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.text2),
          ),
        ],
      ),
    ),
    // Önizleme kırpılmaz: oranı korunur, kenarlar siyah.
    (_, final CameraController c) when c.value.isInitialized => AspectRatio(
      aspectRatio: 1 / c.value.aspectRatio,
      child: Stack(
        fit: .expand,
        children: [
          _Preview(c),
          CustomPaint(
            painter: _MarkerPainter(
              _markers,
              _image,
              c.description.sensorOrientation,
            ),
          ),
          ...widget.overlay,
        ],
      ),
    ),
    _ => const Text(
      'Kamera açılıyor…',
      style: TextStyle(color: AppColors.text2),
    ),
  };
}

/// Önizleme, dikey kilitli ekrana göre sabit yönde.
///
/// `CameraPreview` kullanılmaz: o, kayıtta başlangıçtaki (ya da kilitli) yöne
/// göre döndürür; camerax'ın `buildPreview`'u ise dış katmanın *anlık* sensör
/// yönüyle döndürdüğünü varsayıp onu geri alır. Telefon eğikken ikisi ayrışır,
/// önizleme 90° döner, işaret çerçeveleri kayar. Burada dış dönüş anlık yönle
/// yapılır: iki dönüş birbirini götürür, sonuç hep dikey.
///
/// Kayıtta doku zaten dik gelebilir ([Config.recordingPreviewPreRotated]):
/// o zaman eklentinin sensör dönüşü de geri alınır. Video dosyası ve kare
/// analizi bundan etkilenmez; yalnız ekrandaki görüntü.
class _Preview extends StatelessWidget {
  const _Preview(this.controller);

  final CameraController controller;

  static const _turns = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeRight: 1,
    DeviceOrientation.portraitDown: 2,
    DeviceOrientation.landscapeLeft: 3,
  };

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<CameraValue>(
    valueListenable: controller,
    builder: (context, value, _) => RotatedBox(
      quarterTurns:
          _turns[value.deviceOrientation]! -
          (value.isRecordingVideo && Config.recordingPreviewPreRotated
              ? value.description.sensorOrientation ~/ 90
              : 0),
      child: controller.buildPreview(),
    ),
  );
}

/// Önce siyah hale, üstüne işaret rengi: açık ve koyu zeminde seçilir.
/// Etiket çipi işaret renginde, yazı koyu.
class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.markers, this.image, this.sensorOrientation);

  final List<Marker> markers;
  final Size image;
  final int sensorOrientation;

  static final _halo = Paint()
    ..style = .stroke
    ..strokeWidth = 8
    ..strokeJoin = .round
    ..color = AppColors.markerHalo;

  @override
  void paint(Canvas canvas, Size size) {
    if (image.isEmpty) return;
    for (final m in markers) {
      final color = AppColors.marker(m.id);
      final pts = [
        for (final c in m.corners)
          toPortrait(
            c,
            image,
            sensorOrientation,
          ).scale(size.width, size.height),
      ];
      final path = Path()..addPolygon(pts, true);
      canvas
        ..drawPath(path, _halo)
        ..drawPath(
          path,
          Paint()
            ..style = .stroke
            ..strokeWidth = 3.5
            ..strokeJoin = .round
            ..color = color,
        );
      final label = TextPainter(
        text: TextSpan(
          text: 'ID${m.id}',
          style: const TextStyle(
            color: AppColors.bg,
            fontSize: 11,
            fontWeight: .w700,
          ),
        ),
        textDirection: .ltr,
      )..layout();
      // Çip, işaretin en üst köşesinin hemen üstünde.
      final top = pts.reduce((a, b) => a.dy < b.dy ? a : b);
      final chip = Rect.fromLTWH(
        top.dx,
        top.dy - label.height - 12,
        label.width + 12,
        label.height + 6,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(chip, const Radius.circular(5)),
        Paint()..color = color,
      );
      label
        ..paint(canvas, chip.topLeft + const Offset(6, 3))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_MarkerPainter old) => true;
}
