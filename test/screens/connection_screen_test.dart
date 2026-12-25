import 'dart:async';
import 'dart:io' show HttpOverrides;

import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/robot/sim_link.dart';
import 'package:cdtp79_app/robot/wifi_link.dart';
import 'package:cdtp79_app/screens/connection_screen.dart';
import 'package:cdtp79_app/ui/theme.dart';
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

/// Redmi Note 10S boyutu (≈ 392×873 dp) ve isteğe bağlı büyük yazı.
Future<void> _pump(WidgetTester tester, {double textScale = 1}) async {
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const ConnectionScreen(),
    ),
  );
}

void main() {
  testWidgets('canlı değerler, ek alanlar, bağlantı durumu ve bozuk satırın '
      'nedeni ekranda görünür', (tester) async {
    final link = _FakeLink();
    robot = RobotConnection(link);
    addTearDown(() => robot = null);
    await _pump(tester);

    link.out
      ..add(
        '{"t":1,"seq":1,"pitch":-1.84,"bat_pct":78,"chg":1,'
        '"mode":"DOCK","yaw":92.4}',
      )
      ..add('{"t":2,"pitch":0}');
    link.status.value = 'Bağlandı: CDTP89-ROBOT · MTU 247';
    // Ekran 200 ms'de bir yenilenir.
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('CANLI'), findsOneWidget);
    expect(find.text('Bağlandı: CDTP89-ROBOT · MTU 247'), findsOneWidget);
    expect(find.text('-1.8'), findsOneWidget);
    expect(find.text('°'), findsOneWidget);
    expect(find.text('%78'), findsOneWidget);
    expect(find.text('Şarj oluyor'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // alınan
    expect(find.text('/ 0'), findsOneWidget); // kayıp
    expect(find.text('kopma eşiği 2 s'), findsOneWidget);
    expect(find.text('mode: DOCK'), findsOneWidget);
    expect(find.text('yaw: 92.4'), findsOneWidget);
    expect(find.textContaining('"seq" yok'), findsOneWidget);
    expect(find.text('SİMÜLASYON'), findsNothing);

    await tester.ensureVisible(find.text('Tanılama'));
    await tester.tap(find.text('Tanılama'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('{"t":2,"pitch":0}'), findsOneWidget);
  });

  testWidgets('aranıyor → koptu; 1,3× yazıda taşma yok (UI5)', (tester) async {
    final link = _FakeLink();
    robot = RobotConnection(link);
    addTearDown(() => robot = null);
    await _pump(tester, textScale: 1.3);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('ARANIYOR'), findsOneWidget);

    link.out.add('{"t":1,"seq":1,"pitch":20,"bat_pct":5,"chg":0,"x":1}');
    // Bağlantı saati gerçek saat: 2 s gerçekten beklenir.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2100)),
    );
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('BAĞLANTI KOPTU'), findsOneWidget);
    expect(find.text('Şarj olmuyor'), findsOneWidget);
  });

  testWidgets('robot pil/şarj göndermiyorsa ekran bunu söyler', (tester) async {
    final link = _FakeLink();
    robot = RobotConnection(link);
    addTearDown(() => robot = null);
    await _pump(tester, textScale: 1.3);
    link.out.add('{"t":1,"seq":1,"pitch":0.5}');
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Robot göndermiyor'), findsOneWidget);
    expect(find.textContaining('null'), findsNothing);
    expect(find.text('Şarj olmuyor'), findsNothing);
  });

  testWidgets('robot adresi elle yazılır, sadeleştirilip gösterilir', (
    tester,
  ) async {
    // Test çatısının sahte HTTP istemcisi WebSocket açamıyor; gerçek soket.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    robot = RobotConnection(WifiLink(hosts: const [], port: 1));
    await _pump(tester, textScale: 1.3);
    await tester.tap(find.text('Robot adresi: otomatik'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(find.byType(TextFormField), 'http://127.0.0.1:81/');
    await tester.tap(find.text('Kaydet'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(find.text('Robot adresi: 127.0.0.1'), findsOneWidget);
    await tester.runAsync(robot!.link.stop);
    await tester.pump(const Duration(seconds: 10)); // bekleyen zamanlayıcılar
    robot = null;
  });

  testWidgets('SİM modu: rozetler ve kopma taklidi düğmesi (UI9)', (
    tester,
  ) async {
    final sim = SimLink();
    robot = RobotConnection(sim);
    await _pump(tester, textScale: 1.3);
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('SİM'), findsOneWidget); // üst çubuk
    expect(find.text('SİMÜLASYON'), findsOneWidget); // durum kartı
    expect(find.text('CANLI'), findsOneWidget);
    await tester.tap(find.text('Kopma taklidi'));
    await tester.pump();
    expect(sim.dropout, isTrue);
    expect(find.text('Bağlantıyı geri getir'), findsOneWidget);

    // cancel() Future'ı sahte saat bölgesinde tamamlanmıyor: gerçek bölgede.
    await tester.runAsync(robot!.dispose);
    robot = null;
  });
}
