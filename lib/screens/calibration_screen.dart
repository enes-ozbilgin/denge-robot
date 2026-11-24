import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../vision/aruco_tracker.dart';
import '../vision/pose.dart';

/// Sahne kontrolü: canlı kamera + ArUco + zemindeki konumlar (metre).
/// Test öncesi kurulum burada doğrulanır: 4 işaret görünüyor mu, kamera
/// yüksekliği tripodla tutarlı mı, robot 1 m itilince 1 m okunuyor mu.
class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({super.key});

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  static const _names = {
    Config.markerFloor: 'Zemin',
    Config.markerRobot: 'Robot',
    Config.markerBox: 'Kutu',
    Config.markerStation: 'İstasyon',
  };

  CameraController? _cam;
  ArucoTracker? _tracker;
  final _scene = SceneTracker();
  final _fps = FpsCounter();
  final _clock = Stopwatch()..start();
  bool _busy = false, _disposed = false;
  String? _error;

  List<Marker> _markers = const [];
  Size _image = Size.zero;
  int _fpsNow = 0;

  /// "Başlangıç olarak al" ile kaydedilen robot pozu (şerit metre testi için).
  Pose? _start;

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
      _scene.update(found, size, _clock.elapsed);
      setState(() {
        _markers = found;
        _image = size;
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
            Flexible(
              child: AspectRatio(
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
            ),
            SizedBox(height: 260, child: _panel()),
          ],
        ),
        _ => const Center(child: Text('Kamera açılıyor…')),
      },
    );
  }

  Widget _panel() {
    final now = _clock.elapsed, floor = _scene.floor;
    final robot = _scene.pose(Config.markerRobot, now);
    final start = _start;
    final seen = {for (final m in _markers) m.id};
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      children: [
        _row(
          Config.markerFloor,
          ok: floor != null,
          text: floor == null
              ? 'görünmüyor: zemine, kameranın gördüğü yere koyun'
              : 'kamera ${_m(floor.cameraHeight)} m yukarıda, '
                    '${_m(floor.camera.distance)} m uzakta'
                    '${seen.contains(Config.markerFloor) ? '' : ' (hatırlanıyor)'}',
        ),
        for (final id in [
          Config.markerRobot,
          Config.markerBox,
          Config.markerStation,
        ])
          _markerRow(id, now, seen),
        const Divider(),
        if (start != null && robot != null)
          Text(
            'Başlangıçtan: ${_m(robot.distanceTo(start))} m · '
            'dönüş ${robot.turnFrom(start).toStringAsFixed(0)}°',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: .center,
          ),
        FilledButton.tonal(
          onPressed: robot == null
              ? null
              : () => setState(() => _start = robot),
          child: Text(
            start == null
                ? 'Başlangıç: robotun (ID1) şu anki yeri'
                : 'Başlangıcı buraya taşı',
          ),
        ),
        Text(
          'Analiz: $_fpsNow fps · ${_image.width.toInt()}×${_image.height.toInt()}',
          textAlign: .center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _markerRow(int id, Duration now, Set<int> seen) {
    final p = _scene.pose(id, now);
    final text = switch ((p, _scene.floor)) {
      (_, null) => seen.contains(id) ? 'görünüyor (önce zemin işareti)' : '–',
      _ when _scene.rejected.contains(id) =>
        'tespit bozuk (köşeler kareye uymuyor)',
      (null, _) => 'görünmüyor',
      (final Pose p, _) =>
        'x ${_m(p.x)} · y ${_m(p.y)} m · yön ${p.yaw.toStringAsFixed(0)}° · '
            'h ${_m(p.height)} m${_scene.isFresh(id, now) ? '' : ' (son konum)'}',
    };
    return _row(id, ok: p != null, text: text);
  }

  Widget _row(int id, {required bool ok, required String text}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: .start,
      children: [
        Icon(
          ok ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 18,
          color: ok ? Colors.green : Colors.grey,
        ),
        const SizedBox(width: 6),
        Expanded(child: Text('ID$id ${_names[id]}: $text')),
      ],
    ),
  );
}

String _m(double v) => v.toStringAsFixed(2);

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
