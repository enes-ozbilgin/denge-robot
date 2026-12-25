import 'dart:math' as math;

import '../config.dart';
import '../vision/pose.dart';

/// Şartnamedeki görevler (proje planı "Görev değerlendirme kuralları").
enum TaskKind {
  staticBalance('Statik Denge'),
  guidance('Robot Yönlendirme'),
  charging('Şarj Etme'),
  integrated('Bütünleşik Görev');

  const TaskKind(this.label);
  final String label;
}

/// Yönlendirme görevinde jürinin istediği komut.
enum Direction {
  forward('İleri 1 m'),
  backward('Geri 1 m'),
  left('Sola 90°'),
  right('Sağa 90°');

  const Direction(this.label);
  final String label;
}

/// Test sırasında bir an: konumlar zeminde (metre), [t] testin başından.
class Sample {
  const Sample(
    this.t, {
    this.robot,
    this.box,
    this.station,
    this.pitch,
    this.charging = false,
    this.telemetryAge,
  });

  final Duration t;

  /// İşaret görünmüyorsa (0,5 s tutmadan sonra) null.
  final Pose? robot, box, station;

  /// Robottan gelen son eğim (°); telemetri yoksa null.
  final double? pitch;

  /// Robot şarj bilgisi göndermiyorsa null.
  final bool? charging;

  /// Son telemetri paketinin yaşı; bağlantı hiç yoksa null.
  final Duration? telemetryAge;
}

class Verdict {
  const Verdict({
    required this.passed,
    required this.reason,
    required this.done,
    this.measured = const {},
  });

  final bool passed;

  /// Kullanıcıya gösterilecek gerekçe ("Geçti: 30 s, kayma 4 cm" / "Kaldı: …").
  final String reason;

  /// Görev kendiliğinden bitti mi (Bitir'e basmadan): süre doldu, robot durdu,
  /// şarj başladı ya da sonuç artık değişemez.
  final bool done;

  /// result.json'a yazılacak ölçümler (birimler anahtarda).
  final Map<String, double> measured;
}

/// Toplanan örneklerden geçti/kaldı kararı.
Verdict evaluate(TaskKind kind, List<Sample> s, {Direction? direction}) {
  if (s.isEmpty) return _fail('veri yok', done: false);
  // GRno §3.2: bağlantı 2 s'den uzun koparsa görev kaldı.
  for (final x in s) {
    final age = x.telemetryAge;
    if (age == null || age > Config.staleAfter) {
      return _fail(
        'robot bağlantısı ${_t(x.t)}\'de 2 s\'den uzun koptu',
        done: true,
      );
    }
  }
  return switch (kind) {
    TaskKind.staticBalance => _balance(s),
    TaskKind.guidance => _guidance(s, direction ?? Direction.forward),
    TaskKind.charging => _charging(s, const {}),
    TaskKind.integrated => _integrated(s),
  };
}

Verdict _balance(List<Sample> all) {
  final window = all.where((x) => x.t <= Config.balanceDuration).toList();
  final r = _steady(window, 'robot');
  if (r is Verdict) return r;
  final m = r as Map<String, double>;
  if (all.last.t < Config.balanceDuration) {
    return _fail(
      '${Config.balanceDuration.inSeconds} s dolmadı (${_t(all.last.t)})',
      done: false,
      measured: m,
    );
  }
  return Verdict(
    passed: true,
    done: true,
    reason:
        'Geçti: ${Config.balanceDuration.inSeconds} s dengede, kayma '
        '${_cm(m['kayma_m']!)}, en büyük eğim ${m['max_egim_deg']!.toStringAsFixed(1)}°',
    measured: m,
  );
}

/// Pencere boyunca robot görünür, kayma < 10 cm, eğim ±15° içinde mi?
/// Uygunsa ölçümleri, değilse kaldı kararını döndürür.
Object _steady(List<Sample> w, String who) {
  final start = w.first.robot;
  var drift = 0.0, maxPitch = 0.0;
  for (final x in w) {
    final p = x.robot;
    if (p == null || start == null) {
      return _fail('$who işareti ${_t(x.t)}\'de görünmez oldu', done: true);
    }
    final pitch = (x.pitch ?? 0).abs();
    maxPitch = math.max(maxPitch, pitch);
    if (pitch > Config.balanceMaxPitchDeg) {
      return _fail(
        'eğim ${_t(x.t)}\'de ${pitch.toStringAsFixed(1)}° (sınır ±${Config.balanceMaxPitchDeg.toStringAsFixed(0)}°)',
        done: true,
      );
    }
    drift = math.max(drift, p.distanceTo(start));
    if (drift >= Config.balanceMaxDriftM) {
      return _fail(
        'robot ${_t(x.t)}\'de ${_cm(drift)} kaydı (sınır ${_cm(Config.balanceMaxDriftM)})',
        done: true,
      );
    }
  }
  return {
    'sure_s': w.last.t.inMilliseconds / 1000,
    'kayma_m': drift,
    'max_egim_deg': maxPitch,
  };
}

Verdict _guidance(List<Sample> s, Direction dir) {
  final seen = s.where((x) => x.robot != null).toList();
  if (seen.length < 2) return _fail('robot işareti görünmedi', done: false);
  final a = seen.first.robot!, b = seen.last.robot!;
  final dist = b.distanceTo(a), turn = b.turnFrom(a);
  final m = {'mesafe_m': dist, 'donus_deg': turn};

  // Hareket etti ve son 3 s duruyor → kendiliğinden bitti.
  final moved = dist >= 0.3 || turn.abs() >= 30;
  final last = seen.where((x) => x.t >= seen.last.t - Config.guidanceStopHold);
  final still =
      seen.last.t - seen.first.t >= Config.guidanceStopHold &&
      last.every(
        (x) => x.robot!.distanceTo(b) < 0.03 && x.robot!.turnFrom(b).abs() < 5,
      );
  final done = moved && still;

  switch (dir) {
    case Direction.forward || Direction.backward:
      // Yön, robotun başlangıçta baktığı yöne göre (işaretin üst kenarı).
      final yaw = a.yaw * math.pi / 180;
      final along = (b.x - a.x) * -math.sin(yaw) + (b.y - a.y) * math.cos(yaw);
      final wantForward = dir == Direction.forward;
      if (dist >= 0.3 && (along > 0) != wantForward) {
        return _fail(
          'yanlış yön: ${wantForward ? 'ileri' : 'geri'} istendi, robot ${along > 0 ? 'ileri' : 'geri'} gitti',
          done: done,
          measured: m,
        );
      }
      final ok = dist >= Config.distanceMinM && dist <= Config.distanceMaxM;
      return Verdict(
        passed: ok,
        done: done,
        measured: m,
        reason:
            '${ok ? 'Geçti' : 'Kaldı'}: ${dist.toStringAsFixed(2)} m '
            '(${Config.distanceMinM}–${Config.distanceMaxM} m)',
      );
    case Direction.left || Direction.right:
      final target = dir == Direction.left ? 90.0 : -90.0;
      final ok = (turn - target).abs() <= Config.turnToleranceDeg;
      return Verdict(
        passed: ok,
        done: done,
        measured: m,
        reason:
            '${ok ? 'Geçti' : 'Kaldı'}: ${turn.abs().toStringAsFixed(0)}° '
            '${turn >= 0 ? 'sola' : 'sağa'} (${dir.label} ±${Config.turnToleranceDeg.toStringAsFixed(0)}°)',
      );
  }
}

/// İstasyona yerleşme (ID1–ID3 < 15 cm) ile şarjın başlaması arası ≤ 5 s.
Verdict _charging(List<Sample> s, Map<String, double> before) {
  Duration? docked;
  var closest = double.infinity;
  for (final x in s) {
    final r = x.robot, st = x.station;
    if (r == null || st == null) continue;
    final d = r.distanceTo(st);
    closest = math.min(closest, d);
    if (d < Config.dockMaxDistanceM && docked == null) docked = x.t;
  }
  final m = {...before, if (closest.isFinite) 'istasyon_mesafe_m': closest};
  if (docked == null) {
    return _fail(
      closest.isFinite
          ? 'istasyona yerleşmedi (en yakın ${_cm(closest)}, sınır ${_cm(Config.dockMaxDistanceM)})'
          : 'robot ve istasyon işareti birlikte görünmedi',
      done: false,
      measured: m,
    );
  }
  final dockedAt = docked;
  final charged = s
      .where((x) => x.charging == true && x.t >= dockedAt - Config.dockMaxGap)
      .firstOrNull;
  if (charged == null) {
    return _fail(
      s.last.charging == null
          ? 'robot şarj bilgisi göndermiyor'
          : 'şarj başlamadı',
      done: s.last.t - dockedAt > Config.dockMaxGap,
      measured: m,
    );
  }
  final gap = (charged.t - dockedAt).inMilliseconds.abs() / 1000;
  m['sarj_gecikme_s'] = gap;
  if (gap > Config.dockMaxGap.inMilliseconds / 1000) {
    return _fail(
      'şarj ${gap.toStringAsFixed(1)} s sonra başladı (sınır ${Config.dockMaxGap.inSeconds} s)',
      done: true,
      measured: m,
    );
  }
  return Verdict(
    passed: true,
    done: true,
    measured: m,
    reason:
        'Geçti: istasyona ${_cm(closest)} yerleşti, şarj '
        '${gap.toStringAsFixed(1)} s içinde başladı',
  );
}

Verdict _integrated(List<Sample> s) {
  // 1) Başta 5 s denge.
  final first = s.where((x) => x.t <= Config.integratedStartBalance).toList();
  final steady = _steady(first, 'robot');
  if (steady is Verdict) {
    return _fail(
      'başta ${Config.integratedStartBalance.inSeconds} s dengede durmadı (${steady.reason.replaceFirst('Kaldı: ', '')})',
      done: true,
    );
  }
  if (s.last.t < Config.integratedStartBalance) {
    return _fail('başlangıç dengesi sürüyor', done: false);
  }
  final start = s.first.robot!;
  // 2) Kutu baştan sona robotun üstünde.
  var boxSeen = false, travel = 0.0, boxMax = 0.0;
  for (final x in s) {
    final r = x.robot, b = x.box;
    if (r != null) travel = math.max(travel, r.distanceTo(start));
    if (r == null || b == null) continue;
    boxSeen = true;
    final d = b.distanceTo(r);
    boxMax = math.max(boxMax, d);
    if (d > Config.boxMaxDistanceFromRobotM) {
      return _fail(
        'kutu düştü: ${_t(x.t)}\'de robottan ${_cm(d)} uzaklaştı',
        done: true,
        measured: {'kutu_max_m': boxMax, 'yol_m': travel},
      );
    }
  }
  final m = {'kutu_max_m': boxMax, 'yol_m': travel};
  if (!boxSeen) {
    return _fail('kutu işareti görünmedi', done: false, measured: m);
  }
  // 3) Hedefe hareket.
  if (travel < Config.integratedMinTravelM) {
    return _fail(
      'robot hedefe hareket etmedi (${travel.toStringAsFixed(2)} m)',
      done: false,
      measured: m,
    );
  }
  // 4) İstasyon + şarj.
  return _charging(s, m);
}

Verdict _fail(
  String why, {
  required bool done,
  Map<String, double> measured = const {},
}) => Verdict(
  passed: false,
  done: done,
  reason: 'Kaldı: $why',
  measured: measured,
);

String _t(Duration d) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
String _cm(double m) => '${(m * 100).toStringAsFixed(0)} cm';
