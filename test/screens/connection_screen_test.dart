import 'dart:async';

import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/screens/connection_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets('canlı değerler, ek alanlar, bağlantı durumu ve bozuk satırın '
      'nedeni ekranda görünür', (tester) async {
    final link = _FakeLink();
    robot = RobotConnection(link);
    addTearDown(() => robot = null);
    await tester.pumpWidget(const MaterialApp(home: ConnectionScreen()));

    link.out
      ..add(
        '{"t":1,"seq":1,"pitch":-1.84,"bat_pct":78,"chg":1,'
        '"mode":"DOCK","yaw":92.4}',
      )
      ..add('{"t":2,"pitch":0}');
    link.status.value = 'Bağlandı: CDTP79-ROBOT · MTU 247';
    // Ekran 200 ms'de bir yenilenir.
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Canlı'), findsOneWidget);
    expect(find.text('Bağlandı: CDTP79-ROBOT · MTU 247'), findsOneWidget);
    expect(find.text('-1.8°'), findsOneWidget);
    expect(find.text('%78'), findsOneWidget);
    expect(find.text('Evet'), findsOneWidget);
    expect(find.text('mode: DOCK · yaw: 92.4'), findsOneWidget);
    expect(find.textContaining('"seq" yok'), findsOneWidget);

    await tester.ensureVisible(find.text('Tanılama'));
    await tester.tap(find.text('Tanılama'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('{"t":2,"pitch":0}'), findsOneWidget);
  });
}
