import 'dart:convert';
import 'dart:io';

import 'package:cdtp79_app/recording/ledger.dart';
import 'package:cdtp79_app/recording/recorder.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory base;
  setUp(() => base = Directory.systemTemp.createTempSync('cdtp79_zincir'));
  tearDown(() => base.deleteSync(recursive: true));

  /// Video'lu [n] test kaydeder (her biri bir dakika arayla); klasörleri döner.
  Future<List<Directory>> record(int n) async {
    final dirs = <Directory>[];
    for (var i = 0; i < n; i++) {
      final rec = await TestRecorder.create(
        base,
        TaskKind.guidance,
        direction: Direction.forward,
        wallClock: DateTime(2026, 11, 25, 10, i),
      );
      final tmp = File('${base.path}/tmp.mp4')..writeAsBytesSync([i, 1, 2, 3]);
      await rec.saveVideo(tmp.path);
      await rec.finish(
        const Duration(seconds: 12),
        const Verdict(
          passed: true,
          done: true,
          reason: 'Geçti: 1,00 m',
          measured: {'mesafe_m': 1.0},
        ),
      );
      dirs.add(rec.dir);
    }
    return dirs;
  }

  String name(Directory d) => d.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
  File ledgerFile() => File('${base.path}/ledger.jsonl');

  test(
    'result.json: karar, ölçüm ve dosya özetleri; zincire eklenir',
    () async {
      final [dir] = await record(1);
      final result = jsonDecode(
        File('${dir.path}/result.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(result['gorev'], 'guidance');
      expect(result['yon'], 'forward');
      expect(result['baslangic'], startsWith('2026-11-25T10:00:00'));
      expect(result['sure_s'], 12.0);
      expect(result['gecti'], true);
      expect(result['gerekce'], 'Geçti: 1,00 m');
      expect(result['olcum'], {'mesafe_m': 1.0});
      final files = result['dosyalar'] as Map<String, dynamic>;
      expect(
        files.keys,
        unorderedEquals(['log.jsonl', 'report.html', 'video.mp4']),
      );
      expect(
        files['video.mp4'],
        sha256
            .convert(File('${dir.path}/video.mp4').readAsBytesSync())
            .toString(),
      );

      final entry = jsonDecode(ledgerFile().readAsLinesSync().single) as Map;
      expect(entry['test'], name(dir));
      expect(
        entry['result'],
        sha256
            .convert(File('${dir.path}/result.json').readAsBytesSync())
            .toString(),
      );
      expect(entry['onceki'], isNull, reason: 'ilk halka');
    },
  );

  test('dokunulmamış zincir temiz', () async {
    await record(3);
    final r = await verifyLedger(base);
    expect(r.tests, 3);
    expect(r.problems, isEmpty);
  });

  test('videoda tek byte değişince: BOZUK: <test>', () async {
    final dirs = await record(3);
    final video = File('${dirs[1].path}/video.mp4');
    final bytes = video.readAsBytesSync()..[0] ^= 1;
    video.writeAsBytesSync(bytes);
    expect((await verifyLedger(base)).problems, [
      'BOZUK: ${name(dirs[1])} (video.mp4)',
    ]);
  });

  test('result.json elle düzeltilince (kaldı → geçti) yakalanır', () async {
    final dirs = await record(2);
    final f = File('${dirs[0].path}/result.json');
    f.writeAsStringSync(
      f.readAsStringSync().replaceFirst('"gecti":true', '"gecti":false'),
    );
    expect((await verifyLedger(base)).problems, [
      'BOZUK: ${name(dirs[0])} (result.json)',
    ]);
  });

  test('klasöre dosya eklenir ya da silinirse yakalanır', () async {
    final dirs = await record(2);
    File('${dirs[0].path}/video.mp4').deleteSync();
    File('${dirs[1].path}/ek.txt').writeAsStringSync('x');
    expect((await verifyLedger(base)).problems, [
      'BOZUK: ${name(dirs[0])} (video.mp4 yok)',
      'BOZUK: ${name(dirs[1])} (ek.txt fazla)',
    ]);
  });

  test('ortadaki test klasörü silinince: EKSİK', () async {
    final dirs = await record(3);
    dirs[1].deleteSync(recursive: true);
    expect((await verifyLedger(base)).problems, ['EKSİK: ${name(dirs[1])}']);
  });

  test(
    'ortadaki test zincirden (ve diskten) silinince: zincir kırığı',
    () async {
      final dirs = await record(3);
      final lines = ledgerFile().readAsLinesSync()..removeAt(1);
      ledgerFile().writeAsStringSync('${lines.join('\n')}\n');
      dirs[1].deleteSync(recursive: true);
      expect((await verifyLedger(base)).problems, [
        'ZİNCİR KIRIK: ${name(dirs[2])} öncesi',
      ]);
    },
  );

  test('zincire girmemiş klasör: KAYITSIZ', () async {
    await record(1);
    final fake = Directory('${base.path}/2026-11-25_11-00-00_sarj')
      ..createSync();
    expect((await verifyLedger(base)).problems, ['KAYITSIZ: ${name(fake)}']);
  });

  test('hiç test yokken temiz (ledger yok)', () async {
    final r = await verifyLedger(base);
    expect(r.tests, 0);
    expect(r.problems, isEmpty);
  });
}
