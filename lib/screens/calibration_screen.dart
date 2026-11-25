import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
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
    appBar: AppBar(
      title: const Text('Sahne Kalibrasyonu'),
      actions: const [
        Padding(padding: EdgeInsets.only(right: 12), child: LinkPill()),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          flex: 4,
          child: CameraView(
            onMarkers: _onMarkers,
            overlay: [
              Positioned(
                left: 8,
                top: 8,
                child: HudChip(
                  Text(
                    '$_fpsNow fps · '
                    '${_image.width.toInt()}×${_image.height.toInt()}',
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: HudChip(Text('${_seen().length}/${_names.length}')),
              ),
            ],
          ),
        ),
        Expanded(flex: 3, child: _panel()),
      ],
    ),
  );

  /// Bu karede görülen, sahnedeki 4 işaretten olanlar.
  Set<int> _seen() => {
    for (final m in _markers)
      if (_names.containsKey(m.id)) m.id,
  };

  Widget _panel() {
    final now = _now, floor = _scene.floor;
    final robot = _scene.pose(Config.markerRobot, now);
    final start = _start;
    final seen = _seen();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        Row(
          children: [
            const Expanded(child: SectionLabel('SAHNE KONTROLÜ')),
            Text(
              '${seen.length}/${_names.length} işaret görünüyor',
              style: const TextStyle(fontSize: 12, color: AppColors.text2),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              _row(
                Config.markerFloor,
                floor == null
                    ? _Seen.no
                    : seen.contains(Config.markerFloor)
                    ? _Seen.yes
                    : _Seen.remembered,
                floor == null
                    ? 'görünmüyor: zemine, kameranın gördüğü yere koyun'
                    : 'kamera ${_m(floor.cameraHeight)} m yukarıda, '
                          '${_m(floor.camera.distance)} m uzakta'
                          '${seen.contains(Config.markerFloor) ? '' : ' (hatırlanıyor)'}',
              ),
              for (final id in [
                Config.markerRobot,
                Config.markerBox,
                Config.markerStation,
              ]) ...[const Divider(), _markerRow(id, now, seen)],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionLabel('BAŞLANGIÇTAN'),
                      const SizedBox(height: 2),
                      Text(
                        start != null && robot != null
                            ? '${_m(robot.distanceTo(start))} m · '
                                  '${_deg(robot.turnFrom(start))}°'
                            : '–',
                        style: AppText.tnum.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: FilledButton.tonal(
                    onPressed: robot == null
                        ? null
                        : () => setState(() => _start = robot),
                    child: Text(
                      start == null
                          ? 'Başlangıç: robotun (ID1) şu anki yeri'
                          : 'Başlangıcı buraya taşı',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _markerRow(int id, Duration now, Set<int> seen) {
    final p = _scene.pose(id, now);
    final (state, text) = switch ((p, _scene.floor)) {
      (_, null) =>
        seen.contains(id)
            ? (_Seen.broken, 'görünüyor (önce zemin işareti)')
            : (_Seen.no, 'görünmüyor'),
      _ when _scene.rejected.contains(id) => (
        _Seen.broken,
        'tespit bozuk (köşeler kareye uymuyor)',
      ),
      (null, _) => (_Seen.no, 'görünmüyor'),
      (final Pose p, _) => (
        _scene.isFresh(id, now) ? _Seen.yes : _Seen.remembered,
        'x ${_m(p.x)} · y ${_m(p.y)} m · yön ${_deg(p.yaw)}° · '
            'h ${_m(p.height)} m${_scene.isFresh(id, now) ? '' : ' (son konum)'}',
      ),
    };
    return _row(id, state, text);
  }

  /// İşaret rozeti, ad, ayrıntı, durum ikonu (ikonun da adı var: renk tek işaret değil).
  Widget _row(int id, _Seen state, String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    child: Row(
      children: [
        MarkerBadge(id),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _names[id]!,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                text,
                style: AppText.tnum.copyWith(
                  fontSize: 12,
                  color: state == _Seen.no ? AppColors.text3 : AppColors.text2,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(
          switch (state) {
            _Seen.yes => Icons.check_circle_outline_rounded,
            _Seen.no => Icons.radio_button_unchecked_rounded,
            _Seen.broken => Icons.warning_amber_rounded,
            _Seen.remembered => Icons.history_rounded,
          },
          size: 20,
          color: switch (state) {
            _Seen.yes => AppColors.ok,
            _Seen.no => AppColors.text3,
            _Seen.broken || _Seen.remembered => AppColors.warn,
          },
          semanticLabel: switch (state) {
            _Seen.yes => 'görünüyor',
            _Seen.no => 'görünmüyor',
            _Seen.broken => 'tespit bozuk',
            _Seen.remembered => 'son konum',
          },
        ),
      ],
    ),
  );
}

enum _Seen { yes, no, broken, remembered }

String _m(double v) => v.toStringAsFixed(2);

/// Tam derece; -0.3 → "0" ("-0" değil: -0.0 + 0.0 = 0.0).
String _deg(double v) => (v.roundToDouble() + 0.0).toStringAsFixed(0);
