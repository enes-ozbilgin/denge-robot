import 'dart:async';

import 'link_health.dart';
import 'sim_link.dart';
import 'telemetry.dart';

/// Robotla konuşan taraf: gerçek BLE (T5) veya simülasyon.
abstract interface class RobotLink {
  Stream<Telemetry> get packets;
  Future<void> start();
  Future<void> stop();
}

/// Bir bağlantı + sağlık durumu. Sekme değişince kaybolmasın diye uygulama boyu yaşar.
class RobotConnection {
  RobotConnection(this.link) {
    _sub = link.packets.listen((p) => health.onPacket(p, now));
    link.start();
  }

  final RobotLink link;
  final health = LinkHealth();
  final _clock = Stopwatch()..start();
  late final StreamSubscription<Telemetry> _sub;

  /// Monoton saat; [LinkHealth] sorgularına bu verilir.
  Duration get now => _clock.elapsed;

  Future<void> dispose() async {
    await _sub.cancel();
    await link.stop();
  }
}

/// `--dart-define=SIM=1` (bool.fromEnvironment yalnız "true" kabul ederdi).
const simMode = String.fromEnvironment('SIM') == '1';

/// Uygulamanın tek robot bağlantısı (ilk erişimde başlar).
/// ponytail: global; T5'te BLE bağlanınca burası `BleLink` seçer.
final RobotConnection? robot = simMode ? RobotConnection(SimLink()) : null;
