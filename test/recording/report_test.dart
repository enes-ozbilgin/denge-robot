import 'dart:io';

import 'package:cdtp79_app/recording/ledger.dart';
import 'package:cdtp79_app/recording/recorder.dart';
import 'package:cdtp79_app/recording/report.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory base;
  setUp(() => base = Directory.systemTemp.createTempSync('cdtp79_rapor'));
  tearDown(() => base.deleteSync(recursive: true));

  Future<Directory> record(
    DateTime at,
    TaskKind kind,
    Verdict v, {
    Direction? direction,
  }) async {
    final rec = await TestRecorder.create(
      base,
      kind,
      direction: direction,
      wallClock: at,
    );
    await rec.finish(const Duration(milliseconds: 12340), v);
    return rec.dir;
  }

  const pass = Verdict(
    passed: true,
    done: true,
    reason: 'Geçti: 1,00 m <ileri>',
    measured: {'mesafe_m': 1.0},
  );
  const fail = Verdict(passed: false, done: true, reason: 'Kaldı: kutu düştü');

  test('rapor: ad, görev, tarih, süre, ölçüm, karar ve özetler', () async {
    final dir = await record(
      DateTime(2026, 11, 25, 10, 3, 5),
      TaskKind.guidance,
      pass,
      direction: Direction.forward,
    );
    final html = File('${dir.path}/report.html').readAsStringSync();
    expect(html, contains('2026-11-25_10-03-05_yonlendirme'));
    expect(html, contains('Robot Yönlendirme'));
    expect(html, contains('İleri 1 m'));
    expect(html, contains('25.11.2026 10:03:05'));
    expect(html, contains('12.3 s'));
    expect(html, contains('Mesafe'));
    expect(html, contains('1.00 m'));
    expect(html, contains('GEÇTİ'));
    expect(html, contains('&lt;ileri&gt;'), reason: 'gerekçe HTML kaçışlı');
    final log = await File('${dir.path}/log.jsonl').readAsBytes();
    expect(html, contains(sha256.convert(log).toString()));
  });

  test('rapor mühüre dahil: değişirse Doğrula yakalar', () async {
    final dir = await record(
      DateTime(2026, 11, 25, 10),
      TaskKind.charging,
      fail,
    );
    expect((await verifyLedger(base)).problems, isEmpty);
    final f = File('${dir.path}/report.html');
    f.writeAsStringSync(f.readAsStringSync().replaceFirst('KALDI', 'GEÇTİ'));
    expect((await verifyLedger(base)).problems, [
      'BOZUK: 2026-11-25_10-00-00_sarj (report.html)',
    ]);
  });

  test(
    'geçmiş: en yeni üstte, karar okunur; sonuçsuz klasör de listelenir',
    () async {
      await record(DateTime(2026, 11, 25, 10), TaskKind.staticBalance, pass);
      await record(
        DateTime(2026, 11, 25, 11),
        TaskKind.guidance,
        fail,
        direction: Direction.left,
      );
      Directory('${base.path}/2026-11-25_12-00-00_sarj').createSync();

      final h = await loadHistory(base);
      expect(h.map((e) => e.name), [
        '2026-11-25_12-00-00_sarj',
        '2026-11-25_11-00-00_yonlendirme',
        '2026-11-25_10-00-00_statik-denge',
      ]);
      expect(h[0].result, isNull);
      final r = h[1].result!;
      expect(r.kind, TaskKind.guidance);
      expect(r.direction, Direction.left);
      expect(r.start, DateTime(2026, 11, 25, 11));
      expect(r.duration, const Duration(milliseconds: 12340));
      expect(r.verdict.passed, isFalse);
      expect(r.verdict.reason, 'Kaldı: kutu düştü');
      expect(h[2].result!.verdict.measured, {'mesafe_m': 1.0});
    },
  );

  test('geçmiş: klasör yoksa boş', () async {
    expect(await loadHistory(Directory('${base.path}/yok')), isEmpty);
  });
}
