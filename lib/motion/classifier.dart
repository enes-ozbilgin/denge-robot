import 'dart:collection';
import 'dart:math' as math;

import '../config.dart';
import '../vision/pose.dart';

/// Robotun anlık hareket durumu (proje planı "Hareket ve yön sınıflandırması").
enum Motion {
  staticBalance('Statik denge'),
  forward('İleri gidiyor'),
  backward('Geri gidiyor'),
  turnLeft('Sola dönüyor'),
  turnRight('Sağa dönüyor'),
  recovering('Toparlanıyor'),
  unclear('—');

  const Motion(this.label);
  final String label;
}

/// Son [Config.motionWindow]'luk konum geçmişi + robottan gelen eğimle durum.
///
/// Öncelik: toparlanma (yerinde ve eğim > 8° ya da hızla değişiyor) → dönüş
/// (≥ 15°/s) → hareket (≥ 3 cm/s; ileri/geri robotun baktığı yöne göre) →
/// statik denge (< 3 cm/s, < 10°/s, eğim ±5°). Eşikler arası → belirsiz.
class MotionClassifier {
  final _poses = Queue<(Duration, Pose)>();
  final _pitches = Queue<(Duration, double)>();

  void addPose(Duration at, Pose p) => _poses.add((at, p));
  void addPitch(Duration at, double pitchDeg) => _pitches.add((at, pitchDeg));

  Motion classify(Duration now) {
    for (final q in <Queue<(Duration, Object)>>[_poses, _pitches]) {
      while (q.isNotEmpty && now - q.first.$1 > Config.motionWindow) {
        q.removeFirst();
      }
    }
    if (_poses.length < 2) return Motion.unclear;
    final (t0, a) = _poses.first;
    final (t1, b) = _poses.last;
    final dt = (t1 - t0).inMicroseconds / 1e6;
    // Çok kısa geçmişte hız gürültüden ibaret.
    if (dt < Config.motionWindow.inMicroseconds / 2e6) return Motion.unclear;

    final vx = (b.x - a.x) / dt, vy = (b.y - a.y) / dt;
    final speed = math.sqrt(vx * vx + vy * vy);
    final turnRate = b.turnFrom(a) / dt; // °/s, saat yönünün tersi +

    var maxPitch = 0.0, maxPitchRate = 0.0;
    (Duration, double)? prev;
    for (final s in _pitches) {
      maxPitch = math.max(maxPitch, s.$2.abs());
      if (prev != null && s.$1 > prev.$1) {
        final rate =
            (s.$2 - prev.$2).abs() / ((s.$1 - prev.$1).inMicroseconds / 1e6);
        maxPitchRate = math.max(maxPitchRate, rate);
      }
      prev = s;
    }

    final moving = speed >= Config.movingSpeedMps;
    if (!moving &&
        (maxPitch > Config.recoveryPitchDeg ||
            maxPitchRate >= Config.recoveryPitchRateDps)) {
      return Motion.recovering;
    }
    if (turnRate.abs() >= Config.turningRateDps) {
      return turnRate > 0 ? Motion.turnLeft : Motion.turnRight;
    }
    if (moving) {
      // Robotun baktığı yön: işaretin üst kenarı, zemin +y'den yaw kadar CCW.
      final yaw = b.yaw * math.pi / 180;
      final along = vx * -math.sin(yaw) + vy * math.cos(yaw);
      return along >= 0 ? Motion.forward : Motion.backward;
    }
    if (turnRate.abs() < Config.staticTurnRateDps &&
        maxPitch <= Config.staticPitchDeg) {
      return Motion.staticBalance;
    }
    return Motion.unclear;
  }
}
