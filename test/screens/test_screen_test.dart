import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/screens/test_screen.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:cdtp79_app/ui/theme.dart';
import 'package:cdtp79_app/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('kronometre dd:ss.s; saniye yukarı yuvarlanmaz (59.96 s ≠ 00:60.0)', () {
    String f(int ms) => formatClock(Duration(milliseconds: ms));
    expect(f(0), '00:00.0');
    expect(f(12400), '00:12.4');
    expect(f(59960), '00:59.9');
    expect(f(60000), '01:00.0');
    expect(f(754321), '12:34.3');
  });

  test('her görevin kendi ikonu var', () {
    expect({for (final k in TaskKind.values) taskIcon(k)}, hasLength(4));
  });

  testWidgets('boşta: 4 görev kartı, Yönlendirme seçilince 4 yön; '
      'işaret ve bağlantı yokken bant bunu yazar; 1,3× yazıda taşma yok', (
    tester,
  ) async {
    expect(robot, isNull);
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
        home: const TestScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('GÖREV'), findsOneWidget);
    for (final k in TaskKind.values) {
      expect(find.text(k.label), findsOneWidget);
    }
    expect(find.text(Direction.forward.label), findsNothing);
    expect(find.text('Testi Başlat'), findsOneWidget);
    expect(find.text('Zemin işareti (ID0) görünmüyor'), findsOneWidget);
    expect(find.text('Robot bağlantısı yok'), findsOneWidget);

    await tester.tap(find.text(TaskKind.guidance.label));
    await tester.pump();
    for (final d in Direction.values) {
      expect(find.text(d.label), findsOneWidget);
    }
    // Seçim yalnız renkle değil, ekran okuyucuya da söylenir.
    final semantics = tester.ensureSemantics();
    await tester.tap(find.text(Direction.left.label));
    await tester.pump();
    expect(
      tester.getSemantics(find.text(Direction.left.label)),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(
      tester.getSemantics(find.text(Direction.forward.label)),
      isSemantics(isSelected: false),
    );
    semantics.dispose();
  });
}
