import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../motion/classifier.dart';
import '../recording/recorder.dart';
import '../robot/robot_link.dart';
import '../tasks/evaluator.dart';
import '../tasks/test_run.dart';
import '../vision/aruco_tracker.dart' show FpsCounter;
import '../vision/pose.dart';
import 'camera_view.dart';
import 'result_screen.dart';

/// Canlı izleme: kamera + robotun hareket durumu ("İleri gidiyor"…), eğim,
/// şarj, bağlantı; görev seçimi → Testi Başlat (kayıt başlar) → kronometre →
/// Bitir (ya da sonuç kesinleşince kendiliğinden) → kayıt kapanır → Sonuç.
class TestScreen extends StatefulWidget {
  const TestScreen({super.key});

  @override
  State<TestScreen> createState() => _TestScreenState();
}

class _TestScreenState extends State<TestScreen> {
  final _cam = GlobalKey<CameraViewState>();
  final _scene = SceneTracker();
  final _motion = MotionClassifier();
  final _fps = FpsCounter();
  Duration _now = Duration.zero;
  Duration? _lastPacketAt;
  int _fpsNow = 0;
  TaskKind _kind = TaskKind.staticBalance;
  Direction _direction = Direction.forward;

  TestRun? _run;
  TestRecorder? _rec;
  bool _video = false;
  Duration _lastJpeg = Duration.zero;
  bool? _wasStale;
  StreamSubscription<String>? _telemetry;

  /// Kayıt hazırlanırken / kaydedilirken düğmeler yerine bu yazı görünür.
  String? _busy;

  void _onMarkers(List<Marker> found, Size image, Duration now) {
    _scene.update(found, image, now);
    _fpsNow = _fps.tick(now);
    // Tutulan (eski) konum eklenmez: robot görünmezken "duruyor" sanılmasın.
    final p = _scene.pose(Config.markerRobot, now);
    if (p != null && _scene.isFresh(Config.markerRobot, now)) {
      _motion.addPose(now, p);
    }
    // Yeni telemetri paketinin eğimi, kamera saatine göre eklenir (≤ 1 kare gecikme).
    final conn = robot, h = conn?.health;
    if (h != null && h.lastAt != null && h.lastAt != _lastPacketAt) {
      _lastPacketAt = h.lastAt;
      _motion.addPitch(now, h.last!.pitch);
    }
    final run = _run;
    if (run != null) {
      final t = run.elapsed(now), at = h?.lastAt;
      final box = _scene.pose(Config.markerBox, now);
      final station = _scene.pose(Config.markerStation, now);
      run.record(
        now,
        robot: p,
        box: box,
        station: station,
        pitch: h?.last?.pitch,
        charging: h?.last?.charging ?? false,
        telemetryAge: conn == null || at == null ? null : conn.now - at,
      );
      final rec = _rec;
      if (rec != null) {
        rec.log.pose(
          t,
          robot: p,
          box: box,
          station: station,
          motion: _motion.classify(now).label,
          fps: _fpsNow,
        );
        if (!_video && t - _lastJpeg >= Config.jpegInterval) {
          final jpeg = _cam.currentState?.snapshotJpeg();
          if (jpeg != null) {
            _lastJpeg = t;
            rec.saveFrame(jpeg, t);
          }
        }
        final stale = conn == null || conn.health.isStale(conn.now);
        if (stale != _wasStale) {
          if (_wasStale != null) {
            rec.log.event(t, stale ? 'baglanti_koptu' : 'baglanti_geldi');
          }
          _wasStale = stale;
        }
      }
      if (run.verdict.done) {
        unawaited(_finish(now));
        return;
      }
    }
    setState(() => _now = now);
  }

  Future<void> _start() async {
    final cam = _cam.currentState;
    if (cam == null || _busy != null) return;
    setState(() => _busy = 'Kayıt hazırlanıyor…');
    final direction = _kind == TaskKind.guidance ? _direction : null;
    TestRecorder? rec;
    try {
      final docs = await getApplicationDocumentsDirectory();
      rec = await TestRecorder.create(
        Directory('${docs.path}/tests'),
        _kind,
        direction: direction,
        wallClock: DateTime.now(),
      );
    } catch (e) {
      _snack('Kayıt klasörü açılamadı, test kayıtsız sürüyor: $e');
    }
    final video =
        rec != null && Config.recordVideo && await cam.startRecording();
    if (!mounted) return;
    final run = TestRun(_kind, direction: direction, startedAt: cam.now);
    rec?.log.event(Duration.zero, 'kayit', {'tur': video ? 'video' : 'jpeg'});
    _telemetry = robot?.link.lines.listen(
      (line) => _rec?.log.telemetry(run.elapsed(cam.now), line),
    );
    setState(() {
      _rec = rec;
      _video = video;
      _lastJpeg = -Config.jpegInterval;
      _wasStale = null;
      _run = run;
      _busy = null;
    });
  }

  Future<void> _finish(Duration now) async {
    final run = _run;
    if (run == null) return;
    final verdict = run.verdict, duration = run.elapsed(now), rec = _rec;
    setState(() {
      _run = null;
      _busy = 'Kaydediliyor…';
    });
    await _telemetry?.cancel();
    _telemetry = null;
    try {
      final video = _video ? await _cam.currentState?.stopRecording() : null;
      await rec?.saveVideo(video);
      await rec?.finish(duration, verdict);
    } catch (e) {
      _snack('Kayıt tamamlanamadı: $e');
    }
    if (!mounted) return;
    setState(() {
      _rec = null;
      _busy = null;
    });
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          kind: run.kind,
          direction: run.direction,
          verdict: verdict,
          duration: duration,
          folder: rec?.dir.path,
        ),
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    // Test sürerken sekme değişirse: günlük yarım kalmasın (video kurtarılamaz).
    unawaited(_telemetry?.cancel());
    final run = _run, rec = _rec;
    if (run != null && rec != null) {
      unawaited(
        rec.finish(
          run.elapsed(_now),
          const Verdict(
            passed: false,
            done: true,
            reason: 'Kaldı: test yarıda bırakıldı (ekrandan çıkıldı)',
          ),
        ),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Görev Testi')),
    body: Column(
      children: [
        Flexible(
          child: CameraView(key: _cam, onMarkers: _onMarkers),
        ),
        Padding(padding: const EdgeInsets.all(12), child: _status()),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: _controls(),
        ),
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

  Widget _controls() {
    final busy = _busy;
    if (busy != null) {
      return Row(
        mainAxisAlignment: .center,
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Text(busy),
        ],
      );
    }
    final run = _run;
    if (run != null) {
      final t = run.elapsed(_now);
      return Row(
        children: [
          Column(
            crossAxisAlignment: .start,
            children: [
              Text(
                '${t.inMinutes.toString().padLeft(2, '0')}:'
                '${(t.inMilliseconds % 60000 / 1000).toStringAsFixed(1).padLeft(4, '0')}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(
                '${_rec == null
                    ? 'kayıt yok'
                    : _video
                    ? '● video'
                    : '● JPEG yedeği'}'
                ' · analiz $_fpsNow fps',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const Spacer(),
          FilledButton(
            onPressed: () => _finish(_now),
            child: const Text('Testi Bitir'),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: .min,
      children: [
        DropdownButton<TaskKind>(
          value: _kind,
          isExpanded: true,
          items: [
            for (final k in TaskKind.values)
              DropdownMenuItem(value: k, child: Text(k.label)),
          ],
          onChanged: (k) => setState(() => _kind = k!),
        ),
        if (_kind == TaskKind.guidance)
          Wrap(
            spacing: 6,
            children: [
              for (final d in Direction.values)
                ChoiceChip(
                  label: Text(d.label),
                  selected: _direction == d,
                  onSelected: (_) => setState(() => _direction = d),
                ),
            ],
          ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _start,
            child: const Text('Testi Başlat'),
          ),
        ),
      ],
    );
  }
}
