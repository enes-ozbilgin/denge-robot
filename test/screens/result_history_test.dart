import 'dart:io';

import 'package:cdtp79_app/recording/report.dart';
import 'package:cdtp79_app/screens/history_screen.dart';
import 'package:cdtp79_app/screens/result_screen.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:cdtp79_app/ui/theme.dart';
import 'package:cdtp79_app/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Redmi Note 10S boyutu, 1,3× yazı: taşma olursa test kırılır (UI5).
Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view
    ..physicalSize = const Size(1080, 2400)
    ..devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.3)),
        child: child!,
      ),
      home: home,
    ),
  );
}

TestResult _result(String start, {required bool passed, String? dir}) =>
    TestResult.fromJson({
      'gorev': dir == null ? 'staticBalance' : 'guidance',
      'yon': dir,
      'baslangic': start,
      'sure_s': 12.3,
      'gecti': passed,
      'gerekce': passed ? 'Geçti: 1.02 m' : 'Kaldı: 0.01 m (0.8–1.2 m)',
      'olcum': {'mesafe_m': 1.02},
    });

void main() {
  final today = DateTime(2026, 11, 25, 20);

  test('gün başlığı: bugün, dün, daha eski', () {
    expect(
      dayHeader(DateTime(2026, 11, 25, 0, 5), today),
      'BUGÜN · 25.11.2026',
    );
    expect(
      dayHeader(DateTime(2026, 11, 24, 23, 59), today),
      'DÜN · 24.11.2026',
    );
    expect(dayHeader(DateTime(2026, 11, 2, 9), today), '02.11.2026');
    // Ay ve yıl dönümü: 1 Ocak'ın dünü 31 Aralık.
    expect(
      dayHeader(DateTime(2026, 12, 31, 22), DateTime(2027, 1, 1, 8)),
      'DÜN · 31.12.2026',
    );
  });

  test('klasör adından tarih (sonucu olmayan kayıt da güne düşsün)', () {
    expect(
      folderTime('2026-11-24_21-02-11_sarj'),
      DateTime(2026, 11, 24, 21, 2, 11),
    );
    expect(folderTime('bozuk'), isNull);
  });

  testWidgets('Geçmiş: özet sayıları, gün başlıkları, SONUÇ YOK satırı', (
    tester,
  ) async {
    await _pump(
      tester,
      Scaffold(
        body: HistoryList(
          today: today,
          tests: [
            (
              name: '2026-11-25_12-17-36_yonlendirme',
              dir: Directory('a'),
              result: _result(
                '2026-11-25T12:17:36',
                passed: true,
                dir: 'forward',
              ),
            ),
            (
              name: '2026-11-25_11-52-10_statik-denge',
              dir: Directory('b'),
              result: _result('2026-11-25T11:52:10', passed: false),
            ),
            (
              name: '2026-11-24_21-02-11_sarj',
              dir: Directory('c'),
              result: null,
            ),
          ],
        ),
      ),
    );
    expect(find.text('BUGÜN · 25.11.2026'), findsOneWidget);
    expect(find.text('DÜN · 24.11.2026'), findsOneWidget);
    expect(find.text('Robot Yönlendirme · İleri 1 m'), findsOneWidget);
    expect(find.text('12:17:36 · 12.3 s'), findsOneWidget);
    expect(find.text('GEÇTİ'), findsOneWidget);
    expect(find.text('KALDI'), findsOneWidget);
    expect(find.text('SONUÇ YOK'), findsOneWidget);
    expect(find.text('2026-11-24_21-02-11_sarj'), findsOneWidget);
    // Özet: 2 sonuçlu test, 1 geçti, 1 kaldı.
    expect(find.text('test'), findsOneWidget);
    expect(find.text('geçti'), findsOneWidget);
    expect(find.text('kaldı'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
  });

  testWidgets('Geçmiş boşken ne yapılacağını söyler', (tester) async {
    await _pump(tester, Scaffold(body: HistoryList(tests: const [])));
    expect(find.text('Henüz kayıtlı test yok'), findsOneWidget);
    expect(find.byIcon(Icons.history_rounded), findsOneWidget);
  });

  testWidgets('Sonuç: karar ikon + metin, özet, ölçüm değer/birim, kayıt yok', (
    tester,
  ) async {
    await _pump(
      tester,
      ResultScreen(
        kind: TaskKind.guidance,
        direction: Direction.forward,
        start: DateTime(2026, 11, 25, 12, 17, 36),
        verdict: const Verdict(
          passed: true,
          done: true,
          reason: 'Geçti: 1.02 m (0.8–1.2 m)',
          measured: {'mesafe_m': 1.02, 'donus_deg': 3},
        ),
        duration: const Duration(milliseconds: 12300),
      ),
    );
    expect(find.text('GEÇTİ'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.text('Robot Yönlendirme · İleri 1 m'), findsOneWidget);
    expect(find.text('25.11.2026 12:17:36'), findsOneWidget);
    expect(find.text('12.3 s'), findsOneWidget);
    expect(find.text('ÖLÇÜMLER'), findsOneWidget);
    expect(find.text('Mesafe'), findsOneWidget);
    expect(find.text('1.02'), findsOneWidget);
    expect(find.text('m'), findsOneWidget);
    expect(find.text('Kayıt yok'), findsOneWidget);
    expect(find.text('Doğrula (tüm kayıtlar)'), findsNothing);
  });

  testWidgets('VerdictBanner kaldı: ikon ve metin (renk tek işaret değil)', (
    tester,
  ) async {
    await _pump(
      tester,
      const Scaffold(body: VerdictBanner(passed: false, reason: 'Kaldı: x')),
    );
    expect(find.text('KALDI'), findsOneWidget);
    expect(find.text('Kaldı: x'), findsOneWidget);
    expect(find.byIcon(Icons.cancel_rounded), findsOneWidget);
  });
}
