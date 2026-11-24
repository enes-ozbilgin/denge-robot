import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cdtp79_app/main.dart';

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
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, title), findsOneWidget, reason: tab);
    }

    // Sonuç ekranı sekme değil; Geçmiş'ten açılır.
    await tester.tap(find.text('Geçmiş'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Örnek sonucu aç'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Test Sonucu'), findsOneWidget);
  });
}
