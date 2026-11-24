import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../vision/aruco_tracker.dart';
import '../vision/pose.dart';
import 'camera_view.dart';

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

  final _scene = SceneTracker();
  final _fps = FpsCounter();
  List<Marker> _markers = const [];
  Size _image = Size.zero;
  Duration _now = Duration.zero;
  int _fpsNow = 0;

  /// "Başlangıç olarak al" ile kaydedilen robot pozu (şerit metre testi için).
  Pose? _start;

  void _onMarkers(List<Marker> found, Size image, Duration now) {
    _scene.update(found, image, now);
    setState(() {
      _markers = found;
      _image = image;
      _now = now;
      _fpsNow = _fps.tick(now);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sahne Kalibrasyonu')),
    body: Column(
      children: [
        Flexible(child: CameraView(onMarkers: _onMarkers)),
        SizedBox(height: 260, child: _panel()),
      ],
    ),
  );

  Widget _panel() {
    final now = _now, floor = _scene.floor;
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
