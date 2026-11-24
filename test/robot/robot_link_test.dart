import 'dart:async';

import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/robot/sim_link.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLink implements RobotLink {
  final out = StreamController<String>.broadcast();
  @override
  Stream<String> get lines => out.stream;
  @override
  final ValueNotifier<String> status = ValueNotifier('Robot aranıyor…');
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

void main() {
  test('SimLink ~10 Hz geçerli paket üretir; kopma taklidinde susar', () async {
    final link = SimLink(period: const Duration(milliseconds: 20));
    final conn = RobotConnection(link);
    await Future<void>.delayed(const Duration(milliseconds: 210));
    final before = conn.health.received;
    expect(before, inInclusiveRange(5, 12));
    expect(conn.health.last!.batPct, inInclusiveRange(0, 100));
    expect(conn.health.last!.pitch.abs(), lessThan(15));
    expect(conn.badLines, 0);

    link.dropout = true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(conn.health.received, lessThanOrEqualTo(before + 1));

    link.dropout = false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(conn.health.received, greaterThan(before + 1));
    expect(conn.health.lost, greaterThan(0)); // kopmada seq ilerledi
    await conn.dispose();
  });

  test('RobotConnection: bozuk satırı sayar, nedenini ve ham satırı tutar; '
      'bağlantı durumu değişimlerini olay günlüğüne yazar', () async {
    final link = _FakeLink();
    final conn = RobotConnection(link);
    link.out
      ..add('{"t":1,"seq":1,"pitch":0.5,"bat_pct":50,"chg":0}')
      ..add('{"t":2,"pitch":0.5}');
    link.status.value = 'Bağlandı: CDTP79-ROBOT';
    await Future<void>.delayed(Duration.zero);

    expect(conn.health.received, 1);
    expect(conn.badLines, 1);
    expect(conn.lastError, contains('"seq" yok'));
    expect(conn.lastLine, '{"t":2,"pitch":0.5}');
    expect(conn.events.map((e) => e.$2), [
      'Robot aranıyor…',
      'Bağlandı: CDTP79-ROBOT',
    ]);
    await conn.dispose();
  });
}
