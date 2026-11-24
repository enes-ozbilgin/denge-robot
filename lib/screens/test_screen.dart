import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../motion/classifier.dart';
import '../robot/robot_link.dart';
import '../vision/pose.dart';
import 'camera_view.dart';

/// Canlı izleme: kamera + robotun hareket durumu ("İleri gidiyor"…), eğim,
/// şarj, bağlantı. Görev seçimi ve Başlat/Bitir T10'da eklenir.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  final _scene = SceneTracker();
  final _motion = MotionClassifier();
  Duration _now = Duration.zero;
  Duration? _lastPacketAt;

  void _onMarkers(List<Marker> found, Size image, Duration now) {
    _scene.update(found, image, now);
    // Tutulan (eski) konum eklenmez: robot görünmezken "duruyor" sanılmasın.
    final p = _scene.pose(Config.markerRobot, now);
    if (p != null && _scene.isFresh(Config.markerRobot, now)) {
      _motion.addPose(now, p);
    }
    // Yeni telemetri paketinin eğimi, kamera saatine göre eklenir (≤ 1 kare gecikme).
    final h = robot?.health;
    if (h != null && h.lastAt != null && h.lastAt != _lastPacketAt) {
      _lastPacketAt = h.lastAt;
      _motion.addPitch(now, h.last!.pitch);
    }
    setState(() => _now = now);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Görev Testi')),
    body: Column(
      children: [
        Flexible(child: CameraView(onMarkers: _onMarkers)),
        Padding(padding: const EdgeInsets.all(12), child: _status()),
      ],
    ),
  );

  Widget _status() {
    final text = Theme.of(context).textTheme;
    final label = switch ((
      _scene.floor,
      _scene.pose(Config.markerRobot, _now),
    )) {
      (null, _) => 'Zemin işareti (ID0) görünmüyor',
      (_, null) => 'Robot işareti (ID1) görünmüyor',
      _ => _motion.classify(_now).label,
    };
    final conn = robot;
    final stale = conn == null || conn.health.isStale(conn.now);
    final p = conn?.health.last;
    return Column(
      mainAxisSize: .min,
      children: [
        Text(label, style: text.headlineMedium, textAlign: .center),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: .center,
          children: [
            Icon(
              Icons.circle,
              size: 14,
              color: stale ? Colors.red : Colors.green,
            ),
            const SizedBox(width: 6),
            Text(
              conn == null
                  ? 'Robot bağlantısı yok'
                  : stale || p == null
                  ? 'Telemetri yok (> 2 s)'
                  : 'Eğim ${p.pitch.toStringAsFixed(1)}° · Şarj %${p.batPct}'
                        '${p.charging ? ' (şarj oluyor)' : ''}',
              style: text.titleMedium,
            ),
          ],
        ),
      ],
    );
  }
}
