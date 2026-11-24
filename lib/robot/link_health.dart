import 'dart:collection';

import '../config.dart';
import 'telemetry.dart';

/// Bağlantı sağlığı: canlı mı, kaç paket kayıp, kaç Hz.
///
/// Zaman dışarıdan verilir (`now`, monoton saat) ki testte gerçek saat beklenmesin.
class LinkHealth {
  static const _window = Duration(seconds: 2);

  final _arrivals = Queue<Duration>();
  Telemetry? last;
  Duration? lastAt;
  int received = 0;

  /// `seq` atlamalarından hesaplanan kayıp paket sayısı.
  int lost = 0;

  /// [Config.staleAfter]'dan uzun süren veri kesintileri (şartname: kopma ≤ 2 s).
  final gaps = <Duration>[];

  void onPacket(Telemetry p, Duration now) {
    final at = lastAt;
    if (at != null && now - at > Config.staleAfter) gaps.add(now - at);
    final prev = last;
    // seq geri gider/tekrarlarsa (robot reset, çift paket) kayıp sayılmaz.
    if (prev != null && p.seq > prev.seq + 1) lost += p.seq - prev.seq - 1;
    last = p;
    lastAt = now;
    received++;
    _arrivals.addLast(now);
    _prune(now);
  }

  /// Son paketten bu yana [Config.staleAfter]'dan uzun geçtiyse (veya hiç gelmediyse) kopuk.
  bool isStale(Duration now) {
    final at = lastAt;
    return at == null || now - at > Config.staleAfter;
  }

  /// Son 2 s'deki paket hızı. 1 s pencere 1 Hz akışta 0/1/2 arası zıplar; 2 s daha sakin.
  double hz(Duration now) {
    _prune(now);
    return _arrivals.length / (_window.inMilliseconds / 1000);
  }

  void _prune(Duration now) {
    while (_arrivals.isNotEmpty && now - _arrivals.first >= _window) {
      _arrivals.removeFirst();
    }
  }
}
