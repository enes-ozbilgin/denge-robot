import 'package:cdtp79_app/robot/link_health.dart';
import 'package:cdtp79_app/robot/robot_link.dart';
import 'package:cdtp79_app/robot/sim_link.dart';
import 'package:cdtp79_app/robot/telemetry.dart';
import 'package:cdtp79_app/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _s = Duration(seconds: 1);

LinkHealth _oneAt(Duration t) => LinkHealth()
  ..onPacket(
    Telemetry.parse('{"t":0,"seq":1,"pitch":0,"bat_pct":50,"chg":0}'),
    t,
  );

void main() {
  test('linkState: paket yok → aranıyor, ≤ 2 s → canlı, > 2 s → koptu', () {
    expect(linkState(LinkHealth(), _s * 9), LinkState.searching);
    expect(linkState(_oneAt(Duration.zero), _s * 2), LinkState.live);
    expect(
      linkState(_oneAt(Duration.zero), const Duration(milliseconds: 2100)),
      LinkState.lost,
    );
  });

  test('hap metni her durumda anlamı söyler (renk tek işaret değil, UI4)', () {
    expect(linkPillText(LinkHealth(), _s), 'Aranıyor…');
    // 2 s pencerede 1 paket = 0.5 Hz.
    expect(linkPillText(_oneAt(Duration.zero), _s), 'Canlı · 0.5 Hz');
    expect(
      linkPillText(_oneAt(Duration.zero), const Duration(milliseconds: 5300)),
      'Koptu · 5.3 s',
    );
  });

  testWidgets('LinkPill: bağlantı yoksa gizli; SİM modunda SİM rozeti (UI9)', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LinkPill()));
    expect(find.byType(Text), findsNothing);

    robot = RobotConnection(SimLink());
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: LinkPill())),
    );
    expect(find.text('SİM'), findsOneWidget);
    expect(find.text('Aranıyor…'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Canlı · '), findsOneWidget);

    // cancel() Future'ı sahte saat bölgesinde tamamlanmıyor: gerçek bölgede.
    await tester.runAsync(robot!.dispose);
    robot = null;
  });

  testWidgets('MarkerBadge numarayı, HudChip içeriğini gösterir', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(children: [MarkerBadge(2), HudChip(Text('3/4'))]),
      ),
    );
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3/4'), findsOneWidget);
  });

  testWidgets('MetricTile değer ve birimi ayrı, alt satırı gösterir', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MetricTile(
          icon: Icons.speed_rounded,
          label: 'Eğim',
          value: '-1.8',
          unit: '°',
          footer: Text('kopma eşiği 2 s'),
        ),
      ),
    );
    expect(find.text('Eğim'), findsOneWidget);
    expect(find.text('-1.8'), findsOneWidget);
    expect(find.text('°'), findsOneWidget);
    expect(find.text('kopma eşiği 2 s'), findsOneWidget);
  });
}
