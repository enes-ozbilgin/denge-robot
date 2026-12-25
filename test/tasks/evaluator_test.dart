import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:cdtp79_app/vision/pose.dart';
import 'package:flutter_test/flutter_test.dart';

/// [seconds] boyunca 10 Hz örnek; [at] zamana göre her şeyi üretir.
List<Sample> _run(double seconds, Sample Function(Duration t, double s) at) => [
  for (var i = 0; i <= (seconds * 10).round(); i++)
    at(Duration(milliseconds: i * 100), i / 10),
];

const _ok = Duration(milliseconds: 100); // telemetri taze

Sample _s(
  Duration t, {
  Pose? robot = const Pose(0, 0, 0),
  Pose? box,
  Pose? station,
  double pitch = 2,
  bool charging = false,
  Duration? age = _ok,
}) => Sample(
  t,
  robot: robot,
  box: box,
  station: station,
  pitch: pitch,
  charging: charging,
  telemetryAge: age,
);

void main() {
  group('A — Statik denge', () {
    test('30 s yerinde, eğim küçük → geçti, otomatik bitiş', () {
      final v = evaluate(
        TaskKind.staticBalance,
        _run(30, (t, s) => _s(t, robot: Pose(0.002 * s, 0, 0))),
      );
      expect(v.passed, isTrue, reason: v.reason);
      expect(v.done, isTrue);
      expect(v.measured['kayma_m'], closeTo(0.06, 1e-6));
    });

    test('12 cm kaydı → kaldı', () {
      final v = evaluate(
        TaskKind.staticBalance,
        _run(30, (t, s) => _s(t, robot: Pose(0.004 * s, 0, 0))),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('kaydı'));
    });

    test('eğim bir an 16° → kaldı', () {
      final v = evaluate(
        TaskKind.staticBalance,
        _run(30, (t, s) => _s(t, pitch: s == 12 ? 16 : 3)),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('eğim'));
    });

    test('robot işareti 1 s kayboldu → kaldı', () {
      final v = evaluate(
        TaskKind.staticBalance,
        _run(
          30,
          (t, s) => _s(t, robot: s > 10 && s < 11 ? null : const Pose(0, 0, 0)),
        ),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('görünmez'));
    });

    test('20 s sonra durduruldu → kaldı (süre dolmadı), bitmedi', () {
      final v = evaluate(TaskKind.staticBalance, _run(20, (t, s) => _s(t)));
      expect(v.passed, isFalse);
      expect(v.done, isFalse);
      expect(v.reason, contains('30'));
    });
  });

  group('B — Yönlendirme', () {
    Verdict straight(double meters, Direction dir, {double yaw = 0}) =>
        evaluate(
          TaskKind.guidance,
          // Robot +y'ye bakıyor (yaw 0); 5 s'de y ekseninde [meters] gider, 4 s durur.
          _run(
            9,
            (t, s) => _s(t, robot: Pose(0, meters * (s.clamp(0, 5) / 5), yaw)),
          ),
          direction: dir,
        );

    test('ileri 1,00 m → geçti, durduktan sonra otomatik bitiş', () {
      final v = straight(1.0, Direction.forward);
      expect(v.passed, isTrue, reason: v.reason);
      expect(v.done, isTrue);
      expect(v.measured['mesafe_m'], closeTo(1.0, 1e-9));
    });

    test('sınırlar: 0,79 kaldı, 0,80 geçti, 1,20 geçti, 1,21 kaldı', () {
      expect(straight(0.79, Direction.forward).passed, isFalse);
      expect(straight(0.80, Direction.forward).passed, isTrue);
      expect(straight(1.20, Direction.forward).passed, isTrue);
      expect(straight(1.21, Direction.forward).passed, isFalse);
    });

    test('ileri istenmiş ama robot geri gitti → kaldı (yanlış yön)', () {
      final v = straight(-1.0, Direction.forward);
      expect(v.passed, isFalse);
      expect(v.reason, contains('yön'));
      expect(straight(-1.0, Direction.backward).passed, isTrue);
    });

    test('sola 90° → geçti; 65° → kaldı; sağa istenip sola dönerse kaldı', () {
      Verdict turn(double deg, Direction dir) => evaluate(
        TaskKind.guidance,
        _run(8, (t, s) => _s(t, robot: Pose(0, 0, deg * (s.clamp(0, 4) / 4)))),
        direction: dir,
      );
      expect(turn(90, Direction.left).passed, isTrue);
      expect(turn(110, Direction.left).passed, isTrue);
      expect(turn(65, Direction.left).passed, isFalse);
      expect(turn(-90, Direction.right).passed, isTrue);
      expect(turn(90, Direction.right).passed, isFalse);
    });

    test('robot henüz hareket etmediyse bitmedi', () {
      final v = evaluate(
        TaskKind.guidance,
        _run(5, (t, s) => _s(t)),
        direction: Direction.forward,
      );
      expect(v.done, isFalse);
      expect(v.passed, isFalse);
    });
  });

  group('C — Şarj', () {
    const station = Pose(0, 1, 0);
    Verdict dock({required double dockAt, required double? chargeAt}) =>
        evaluate(
          TaskKind.charging,
          _run(15, (t, s) {
            // [dockAt]'a kadar istasyona 50 cm, sonra 8 cm.
            return _s(
              t,
              robot: Pose(0, s < dockAt ? 0.5 : 0.92, 0),
              station: station,
              charging: chargeAt != null && s >= chargeAt,
            );
          }),
        );

    test('yerleşti (8 cm), 2 s sonra şarj başladı → geçti', () {
      final v = dock(dockAt: 6, chargeAt: 8);
      expect(v.passed, isTrue, reason: v.reason);
      expect(v.done, isTrue);
      expect(v.measured['sarj_gecikme_s'], closeTo(2, 0.11));
    });

    test('şarj 6 s sonra başladı → kaldı', () {
      final v = dock(dockAt: 6, chargeAt: 12);
      expect(v.passed, isFalse);
      expect(v.reason, contains('5 s'));
    });

    test('şarj hiç başlamadı → kaldı', () {
      expect(dock(dockAt: 6, chargeAt: null).reason, contains('şarj'));
    });

    test('robot şarj bilgisi göndermiyorsa nedeni söylenir → kaldı', () {
      final v = evaluate(
        TaskKind.charging,
        _run(
          8,
          (t, s) => Sample(
            t,
            robot: const Pose(0, 0.92, 0),
            station: station,
            pitch: 0,
            charging: null,
            telemetryAge: Duration.zero,
          ),
        ),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('şarj bilgisi göndermiyor'));
    });

    test('istasyona 15 cm\'den fazla yaklaşamadı → kaldı', () {
      final v = evaluate(
        TaskKind.charging,
        _run(
          10,
          (t, s) => _s(
            t,
            robot: const Pose(0, 0.8, 0),
            station: station,
            charging: true,
          ),
        ),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('yerleşmedi'));
    });
  });

  group('E — Bütünleşik', () {
    const station = Pose(1, 1, 0);
    // 0–6 s denge, 6–16 s istasyona gider, 17 s'de şarj başlar.
    Pose robotAt(double s) => s < 6
        ? const Pose(0, 0, 0)
        : Pose(
            (s - 6).clamp(0, 10) / 10 * 0.95,
            (s - 6).clamp(0, 10) / 10 * 0.95,
            0,
          );

    test('denge → hareket → kutu üstünde → şarj → geçti', () {
      final v = evaluate(
        TaskKind.integrated,
        _run(20, (t, s) {
          final r = robotAt(s);
          return _s(
            t,
            robot: r,
            box: Pose(r.x + 0.03, r.y, 0),
            station: station,
            charging: s >= 17,
          );
        }),
      );
      expect(v.passed, isTrue, reason: v.reason);
      expect(v.done, isTrue);
    });

    test('kutu robottan uzaklaştı → kaldı: kutu düştü', () {
      final v = evaluate(
        TaskKind.integrated,
        _run(20, (t, s) {
          final r = robotAt(s);
          final box = s < 10
              ? Pose(r.x + 0.03, r.y, 0)
              : const Pose(0.4, 0.4, 0);
          return _s(t, robot: r, box: box, station: station, charging: s >= 17);
        }),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('kutu düştü'));
    });

    test('başta 5 s dengede durmadan yola çıktı → kaldı', () {
      final v = evaluate(
        TaskKind.integrated,
        _run(20, (t, s) {
          final r = Pose(s / 20 * 0.95, s / 20 * 0.95, 0);
          return _s(
            t,
            robot: r,
            box: Pose(r.x, r.y, 0),
            station: station,
            charging: s >= 19,
          );
        }),
      );
      expect(v.passed, isFalse);
      expect(v.reason, contains('5 s'));
    });
  });

  test('her görevde: telemetri 2 s\'den uzun kesildi → kaldı (GRno)', () {
    final v = evaluate(
      TaskKind.staticBalance,
      _run(
        30,
        (t, s) => _s(
          t,
          age: s > 15 && s < 18
              ? Duration(milliseconds: ((s - 15) * 1000).round())
              : _ok,
        ),
      ),
    );
    expect(v.passed, isFalse);
    expect(v.reason, contains('bağlantı'));
  });
}
