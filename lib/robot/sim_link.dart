import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'robot_link.dart';

/// Robotsuz geliştirme için sahte robot: 10 Hz salınan eğim, 20 s'de bir
/// şarja girip çıkan batarya. Satırlar gerçek robottakiyle aynı JSON biçiminde.
class SimLink implements RobotLink {
  SimLink({this.period = const Duration(milliseconds: 100)});

  final Duration period;

  /// Kopma taklidi: true iken paket gönderilmez ama `seq` ilerler (kayıp sayılır).
  bool dropout = false;

  final _out = StreamController<String>.broadcast();
  final _clock = Stopwatch();
  Timer? _timer;
  int _seq = 0;
  double _bat = 80;

  @override
  Stream<String> get lines => _out.stream;

  @override
  final ValueNotifier<String> status = ValueNotifier('Simülasyon modu');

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
    _out.add(
      jsonEncode({
        't': t,
        'seq': _seq,
        'pitch': double.parse((4 * math.sin(t / 800)).toStringAsFixed(2)),
        'bat_pct': _bat.round(),
        'chg': charging ? 1 : 0,
        'mode': 'SIM',
      }),
    );
  }
}
