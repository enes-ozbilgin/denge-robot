import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/robot/sim_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SimLink ~10 Hz geçerli paket üretir; kopma taklidinde susar', () async {
    final link = SimLink(period: const Duration(milliseconds: 20));
    final conn = RobotConnection(link);
    await Future<void>.delayed(const Duration(milliseconds: 210));
    final before = conn.health.received;
    expect(before, inInclusiveRange(5, 12));
    expect(conn.health.last!.batPct, inInclusiveRange(0, 100));
    expect(conn.health.last!.pitch.abs(), lessThan(15));

    link.dropout = true;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(conn.health.received, lessThanOrEqualTo(before + 1));

    link.dropout = false;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(conn.health.received, greaterThan(before + 1));
    expect(conn.health.lost, greaterThan(0)); // kopmada seq ilerledi
    await conn.dispose();
  });
}
