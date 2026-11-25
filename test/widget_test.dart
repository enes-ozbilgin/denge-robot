import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cdtp79_app/main.dart';
import 'package:cdtp79_app/screens/result_screen.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';

void main() {
  testWidgets('5 ekran arasında gezinilebiliyor', (tester) async {
    await tester.pumpWidget(const App());

    // Açılışta Bağlantı ekranı.
    expect(find.widgetWithText(AppBar, 'Robot Bağlantısı'), findsOneWidget);

    const tabs = {
      'Kalibrasyon': 'Sahne Kalibrasyonu',
      'Test': 'Görev Testi',
      'Geçmiş': 'Test Geçmişi',
      'Bağlantı': 'Robot Bağlantısı',
    };
    for (final MapEntry(key: tab, value: title) in tabs.entries) {
      await tester.tap(find.text(tab));
      // Geçmiş, klasörü okurken dönen gösterge gösterir: settle beklenmez.
      await tester.pump(const Duration(seconds: 1));
      expect(find.widgetWithText(AppBar, title), findsOneWidget, reason: tab);
    }
  });

  testWidgets('Sonuç ekranı karar, görev ve ölçümü gösteriyor', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ResultScreen(
          kind: TaskKind.guidance,
          direction: Direction.forward,
          verdict: Verdict(
            passed: true,
            done: true,
            reason: 'Geçti: 1,00 m',
            measured: {'mesafe_m': 1.0},
          ),
          duration: Duration(seconds: 12),
        ),
      ),
    );
    expect(find.widgetWithText(AppBar, 'Test Sonucu'), findsOneWidget);
    expect(find.text('GEÇTİ'), findsOneWidget);
    expect(find.text('Robot Yönlendirme · İleri 1 m'), findsOneWidget);
    expect(find.text('1.00'), findsOneWidget);
    expect(find.text('m'), findsOneWidget);
  });
}
