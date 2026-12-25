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
import '../ui/theme.dart';
import '../ui/widgets.dart';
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

  /// Testin başladığı an (duvar saati), Sonuç ekranı için.
  DateTime? _startedAt;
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
        charging: h?.last?.charging,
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
    final started = DateTime.now();
    try {
      final docs = await getApplicationDocumentsDirectory();
      rec = await TestRecorder.create(
        Directory('${docs.path}/tests'),
        _kind,
        direction: direction,
        wallClock: started,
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
      _startedAt = started;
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
          start: _startedAt,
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
  Widget build(BuildContext context) {
    final run = _run;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Görev Testi'),
        actions: const [
          Padding(padding: EdgeInsets.only(right: 12), child: LinkPill()),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: CameraView(
              key: _cam,
              onMarkers: _onMarkers,
              overlay: [
                Positioned(
                  left: 8,
                  top: 8,
                  child: Row(
                    children: [
                      if (run != null) ...[
                        HudChip(
                          Row(
                            children: [
                              // Yanıp sönme kamera karesinin saatinden: ek zamanlayıcı yok.
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: (_now.inMilliseconds ~/ 500).isEven
                                      ? AppColors.bad
                                      : AppColors.badLine,
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Text(
                                'KAYIT',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      HudChip(
                        Text(switch ((run, _rec, _video)) {
                          (null, _, _) => '$_fpsNow fps',
                          (_, null, _) => 'kayıt yok · $_fpsNow fps',
                          (_, _, true) => 'video · $_fpsNow fps',
                          _ => 'JPEG yedeği · $_fpsNow fps',
                        }),
                      ),
                    ],
                  ),
                ),
                Positioned(left: 0, right: 0, bottom: 0, child: _band()),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: AppColors.surface1,
              border: Border(top: BorderSide(color: AppColors.line)),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: _controls(),
          ),
        ],
      ),
    );
  }

  /// Kameranın alt bandı: hareket ikonu + etiket, altında eğim · şarj.
  /// ID0/ID1 yoksa hareket yerine bunu yazar.
  Widget _band() {
    final missing = switch ((
      _scene.floor,
      _scene.pose(Config.markerRobot, _now),
    )) {
      (null, _) => 'Zemin işareti (ID0) görünmüyor',
      (_, null) => 'Robot işareti (ID1) görünmüyor',
      _ => null,
    };
    final motion = _motion.classify(_now);
    final conn = robot;
    final stale = conn == null || conn.health.isStale(conn.now);
    final p = conn?.health.last;
    return Container(
      color: AppColors.scrim,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(
            missing != null ? Icons.warning_amber_rounded : _motionIcon(motion),
            size: 28,
            color: missing != null ? AppColors.warn : AppColors.accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(missing ?? motion.label, style: AppText.motion),
                Text(
                  conn == null
                      ? 'Robot bağlantısı yok'
                      : stale || p == null
                      ? 'Telemetri yok (> ${Config.staleAfter.inSeconds} s)'
                      : 'Eğim ${p.pitch.toStringAsFixed(1)}°'
                            '${p.batPct == null ? '' : ' · Şarj %${p.batPct}'}'
                            '${p.charging == true ? ' (şarj oluyor)' : ''}',
                  style: AppText.tnum.copyWith(
                    fontSize: 12,
                    color: conn != null && stale
                        ? AppColors.warn
                        : AppColors.text2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    final busy = _busy;
    if (busy != null) {
      return SizedBox(
        height: 84,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Text(busy, style: const TextStyle(color: AppColors.text2)),
          ],
        ),
      );
    }
    final run = _run;
    if (run != null) {
      final dir = run.direction;
      return Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatClock(run.elapsed(_now)),
                    style: AppText.timer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${run.kind.label}${dir == null ? '' : ' · ${dir.label}'}',
                  style: const TextStyle(fontSize: 13, color: AppColors.text2),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.bad,
              foregroundColor: AppColors.inkDanger,
              minimumSize: const Size(0, 52),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: () => _finish(_now),
            icon: const Icon(Icons.stop_rounded),
            label: const Text('Testi Bitir'),
          ),
        ],
      );
    }
    final kinds = TaskKind.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SectionLabel('GÖREV'),
        const SizedBox(height: 10),
        for (var row = 0; row < kinds.length; row += 2) ...[
          if (row > 0) const SizedBox(height: 8),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final k in kinds.skip(row).take(2)) ...[
                  if (k != kinds[row]) const SizedBox(width: 8),
                  Expanded(
                    child: _Choice(
                      selected: _kind == k,
                      onTap: () => setState(() => _kind = k),
                      minHeight: 52,
                      card: true,
                      child: Row(
                        children: [
                          Icon(
                            taskIcon(k),
                            size: 20,
                            color: _kind == k
                                ? AppColors.accent
                                : AppColors.text2,
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Text(k.label)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (_kind == TaskKind.guidance) ...[
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final d in Direction.values) ...[
                  if (d != Direction.values.first) const SizedBox(width: 6),
                  Expanded(
                    child: _Choice(
                      selected: _direction == d,
                      onTap: () => setState(() => _direction = d),
                      minHeight: 44,
                      card: false,
                      child: Text(d.label, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          onPressed: _start,
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Testi Başlat'),
        ),
      ],
    );
  }
}

IconData _motionIcon(Motion m) => switch (m) {
  Motion.staticBalance => Icons.balance_rounded,
  Motion.forward => Icons.arrow_upward_rounded,
  Motion.backward => Icons.arrow_downward_rounded,
  Motion.turnLeft => Icons.rotate_left_rounded,
  Motion.turnRight => Icons.rotate_right_rounded,
  Motion.recovering => Icons.sync_rounded,
  Motion.unclear => Icons.more_horiz_rounded,
};

/// Kronometre `dd:ss.s`. Onda bire kesilir, yuvarlanmaz: 59.96 s "00:60.0" olmaz.
String formatClock(Duration t) {
  final tenths = t.inMilliseconds ~/ 100;
  final s = tenths % 600;
  return '${(tenths ~/ 600).toString().padLeft(2, '0')}:'
      '${(s ~/ 10).toString().padLeft(2, '0')}.${s % 10}';
}

/// Seçilebilir kutu. Görev kartı (card): seçiliyken vurgu kabı + vurgu kenarı.
/// Yön çipi: seçiliyken vurgu dolgu, koyu yazı. Seçim ekran okuyucuya da söylenir.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.selected,
    required this.onTap,
    required this.minHeight,
    required this.card,
    required this.child,
  });

  final bool selected, card;
  final VoidCallback onTap;
  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (bg, edge, fg) = switch ((card, selected)) {
      (true, true) => (
        AppColors.accentContainer,
        const BorderSide(color: AppColors.accent, width: 1.5),
        AppColors.text1,
      ),
      (true, false) => (
        AppColors.surface2,
        const BorderSide(color: AppColors.line),
        AppColors.text2,
      ),
      (false, true) => (AppColors.accent, BorderSide.none, AppColors.ink),
      (false, false) => (
        AppColors.surface2,
        const BorderSide(color: AppColors.lineControl),
        AppColors.text1,
      ),
    };
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(card ? 12 : 10),
      side: edge,
    );
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: card ? 10 : 4),
              child: Align(
                alignment: card ? Alignment.centerLeft : Alignment.center,
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: fg,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
