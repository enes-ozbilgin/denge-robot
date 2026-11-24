import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'robot_link.dart';
import 'telemetry.dart';

/// Robotsuz geliştirme için sahte robot: 10 Hz salınan eğim, 20 s'de bir
/// şarja girip çıkan batarya. Paketler gerçek JSON yolundan geçer.
class SimLink implements RobotLink {
  SimLink({this.period = const Duration(milliseconds: 100)});

  final Duration period;

  /// Kopma taklidi: true iken paket gönderilmez ama `seq` ilerler (kayıp sayılır).
  bool dropout = false;

  final _out = StreamController<Telemetry>.broadcast();
  final _clock = Stopwatch();
  Timer? _timer;
  int _seq = 0;
  double _bat = 80;

  @override
  Stream<Telemetry> get packets => _out.stream;

  @override
  Future<void> start() async {
    _clock.start();
    _timer ??= Timer.periodic(period, (_) => _tick());
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    _seq++;
    final t = _clock.elapsedMilliseconds;
    final charging = (t ~/ 20000).isOdd;
    _bat = (_bat + (charging ? 0.05 : -0.01)).clamp(0, 100);
    if (dropout) return;
    final line = jsonEncode({
      't': t,
      'seq': _seq,
      'pitch': double.parse((4 * math.sin(t / 800)).toStringAsFixed(2)),
      'bat_pct': _bat.round(),
      'chg': charging ? 1 : 0,
      'mode': 'SIM',
    });
    _out.add(Telemetry.tryParse(line)!);
  }
}
