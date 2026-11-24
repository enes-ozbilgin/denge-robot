import 'dart:math' as math;

import 'package:cdtp79_app/motion/classifier.dart';
import 'package:cdtp79_app/vision/pose.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(int v) => Duration(milliseconds: v);

/// 1 s boyunca 30 Hz poz: [x0], [y0]'dan [vx], [vy] m/s ile, yön [yaw0]'dan
/// [yawRate] °/s ile; robot eğimi [pitch] (zamana bağlı).
MotionClassifier _feed({
  double x0 = 0,
  double y0 = 0,
  double vx = 0,
  double vy = 0,
  double yaw0 = 0,
  double yawRate = 0,
  double Function(double t)? pitch,
}) {
  final c = MotionClassifier();
  for (var i = 0; i <= 30; i++) {
    final t = i / 30;
    final at = _ms((t * 1000).round());
    c.addPose(at, Pose(x0 + vx * t, y0 + vy * t, wrapDeg(yaw0 + yawRate * t)));
    c.addPitch(at, pitch?.call(t) ?? 1.0);
  }
  return c;
}

Motion _now(MotionClassifier c) => c.classify(_ms(1000));

void main() {
  group('Kural 1 — statik denge', () {
    test('kıpırdamıyor, eğim ±5° içinde → statik denge', () {
      final c = _feed(pitch: (t) => 3 * math.sin(t * 6));
      expect(_now(c), Motion.staticBalance);
    });

    test('kıpırdamıyor ama eğim 6° → statik denge değil (belirsiz)', () {
      expect(_now(_feed(pitch: (_) => 6)), Motion.unclear);
    });

    test('2 cm/s sürünme eşiğin altında → statik denge', () {
      expect(_now(_feed(vy: 0.02)), Motion.staticBalance);
    });
  });

  group('Kural 2 — ileri / geri (robotun baktığı yöne göre)', () {
    test('yön 0° (+y\'ye bakıyor), +y\'ye gidiyor → ileri', () {
      expect(_now(_feed(vy: 0.2)), Motion.forward);
    });

    test('aynı hareket, robot ters bakıyorsa (yön 180°) → geri', () {
      expect(_now(_feed(vy: 0.2, yaw0: 180)), Motion.backward);
    });

    test('yön 90° (−x\'e bakıyor), −x\'e gidiyor → ileri; +x\'e → geri', () {
      expect(_now(_feed(vx: -0.2, yaw0: 90)), Motion.forward);
      expect(_now(_feed(vx: 0.2, yaw0: 90)), Motion.backward);
    });
  });

  group('Kural 3 — sola / sağa dönüş', () {
    test('saat yönünün tersi 30°/s → sola, saat yönü → sağa', () {
      expect(_now(_feed(yawRate: 30)), Motion.turnLeft);
      expect(_now(_feed(yawRate: -30)), Motion.turnRight);
    });

    test('±180° sınırından geçen dönüş de doğru (son 0,5 s: 175° → −170°)', () {
      expect(_now(_feed(yaw0: 160, yawRate: 30)), Motion.turnLeft);
    });

    test('12°/s: dönüş eşiği (15) ile statik eşiği (10) arası → belirsiz', () {
      expect(_now(_feed(yawRate: 12)), Motion.unclear);
    });
  });

  group('Kural 4 — toparlanma', () {
    test(
      'yerinde, eğim 12°\'den yavaşça düzeliyor (hâlâ > 8°) → toparlanma',
      () {
        expect(_now(_feed(pitch: (t) => 12 - 3 * t)), Motion.recovering);
      },
    );

    test('eğim küçük ama hızla değişiyor (0→6° / 0,2 s) → toparlanma', () {
      expect(
        _now(_feed(pitch: (t) => t > 0.8 ? 30 * (t - 0.8) : 0)),
        Motion.recovering,
      );
    });

    test('eğim 10° ama robot gidiyor → toparlanma değil, ileri', () {
      expect(_now(_feed(vy: 0.2, pitch: (_) => 10)), Motion.forward);
    });
  });

  group('Veri eksikse', () {
    test('poz yoksa ya da tek pozsa → belirsiz', () {
      expect(MotionClassifier().classify(_ms(0)), Motion.unclear);
      final c = MotionClassifier()..addPose(_ms(0), const Pose(0, 0, 0));
      expect(c.classify(_ms(0)), Motion.unclear);
    });

    test('robot görünmez olunca eski pozlar düşer → belirsiz', () {
      expect(_feed(vy: 0.2).classify(_ms(2000)), Motion.unclear);
    });

    test('telemetri (eğim) yoksa yalnız konuma göre karar verilir', () {
      final c = MotionClassifier();
      for (var i = 0; i <= 15; i++) {
        c.addPose(_ms(i * 33), const Pose(0.1, 0.1, 45));
      }
      expect(c.classify(_ms(15 * 33)), Motion.staticBalance);
    });
  });
}
