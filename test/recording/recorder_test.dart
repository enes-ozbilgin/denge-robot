import 'dart:convert';
import 'dart:io';

import 'package:cdtp79_app/recording/recorder.dart';
import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:cdtp79_app/vision/pose.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _ms(int v) => Duration(milliseconds: v);

List<Map<String, dynamic>> _lines(String s) => [
  for (final l in const LineSplitter().convert(s))
    jsonDecode(l) as Map<String, dynamic>,
];

void main() {
  test('klasör adı: tarih-saat + görev (dosya sisteminde güvenli)', () {
    expect(
      testFolderName(DateTime(2026, 11, 24, 21, 30, 5), TaskKind.staticBalance),
      '2026-11-24_21-30-05_statik-denge',
    );
    expect(
      testFolderName(DateTime(2026, 1, 2, 3, 4, 5), TaskKind.integrated),
      '2026-01-02_03-04-05_butunlesik',
    );
  });

  group('TestLog (log.jsonl)', () {
    test('başlangıç satırı görevi, yönü ve duvar saatini taşır', () {
      final out = StringBuffer();
      TestLog(out).start(
        TaskKind.guidance,
        Direction.left,
        DateTime(2026, 11, 24, 21, 30, 5),
      );
      final l = _lines(out.toString()).single;
      expect(l['t'], 0);
      expect(l['olay'], 'basla');
      expect(l['gorev'], 'guidance');
      expect(l['yon'], 'left');
      expect(l['saat'], startsWith('2026-11-24T21:30:05'));
    });

    test('konum satırları 10 Hz\'e seyreltilir (30 Hz kare akışında)', () {
      final out = StringBuffer();
      final log = TestLog(out);
      for (var i = 0; i < 30; i++) {
        log.pose(
          _ms(i * 33),
          robot: const Pose(0.1234, -0.5, 12.34),
          motion: 'Statik denge',
        );
      }
      final lines = _lines(out.toString());
      expect(lines.length, inInclusiveRange(9, 11));
      expect(lines.first['robot'], [0.123, -0.5, 12.3]);
      expect(lines.first['hareket'], 'Statik denge');
    });

    test(
      'telemetri ham satırı JSON olarak gömülür; bozuksa metin olarak saklanır',
      () {
        final out = StringBuffer();
        TestLog(out)
          ..telemetry(_ms(1500), '{"t":1,"seq":2,"pitch":-1.5}')
          ..telemetry(_ms(1700), '{"t":1,"seq"');
        final lines = _lines(out.toString());
        expect(lines[0]['t'], 1.5);
        expect(lines[0]['telemetri'], {'t': 1, 'seq': 2, 'pitch': -1.5});
        expect(lines[1]['telemetri'], '{"t":1,"seq"');
      },
    );

    test('bitiş satırı kararı, gerekçeyi ve ölçümleri taşır', () {
      final out = StringBuffer();
      TestLog(out).finish(
        _ms(30000),
        const Verdict(
          passed: true,
          done: true,
          reason: 'Geçti: 30 s',
          measured: {'kayma_m': 0.04},
        ),
      );
      final l = _lines(out.toString()).single;
      expect(l['olay'], 'bitis');
      expect(l['gecti'], true);
      expect(l['gerekce'], 'Geçti: 30 s');
      expect(l['olcum'], {'kayma_m': 0.04});
    });
  });

  group('TestRecorder (dosyalar)', () {
    late Directory base;
    setUp(() => base = Directory.systemTemp.createTempSync('cdtp79_kayit'));
    tearDown(() => base.deleteSync(recursive: true));

    test(
      'klasör + log.jsonl; video taşınır; JPEG kareleri frames/ altına',
      () async {
        final rec = await TestRecorder.create(
          base,
          TaskKind.staticBalance,
          wallClock: DateTime(2026, 11, 24, 21, 30, 5),
        );
        expect(rec.dir.path, endsWith('2026-11-24_21-30-05_statik-denge'));

        final fakeVideo = File('${base.path}/camerax_tmp.mp4')
          ..writeAsBytesSync([0, 0, 0, 24, 102, 116, 121, 112]); // "....ftyp"
        await rec.saveVideo(fakeVideo.path);
        await rec.saveFrame([1, 2, 3], _ms(500));
        await rec.saveFrame([4, 5, 6], _ms(1000));
        await rec.finish(
          _ms(30000),
          const Verdict(passed: false, done: true, reason: 'Kaldı: x'),
        );

        expect(
          File('${rec.dir.path}/video.mp4').readAsBytesSync(),
          hasLength(8),
        );
        expect(
          fakeVideo.existsSync(),
          isFalse,
          reason: 'geçici dosya taşınmalı',
        );
        final frames = Directory('${rec.dir.path}/frames').listSync()
          ..sort((a, b) => a.path.compareTo(b.path));
        expect(frames.map((f) => f.uri.pathSegments.last), [
          '000500.jpg',
          '001000.jpg',
        ]);
        final log = _lines(
          File('${rec.dir.path}/log.jsonl').readAsStringSync(),
        );
        expect(log.first['olay'], 'basla');
        expect(log.last['olay'], 'bitis');
      },
    );

    test('aynı saniyede iki test: klasör çakışmaz', () async {
      final at = DateTime(2026, 11, 24, 21, 30, 5);
      final a = await TestRecorder.create(
        base,
        TaskKind.charging,
        wallClock: at,
      );
      final b = await TestRecorder.create(
        base,
        TaskKind.charging,
        wallClock: at,
      );
      expect(a.dir.path, isNot(b.dir.path));
      await a.finish(
        Duration.zero,
        const Verdict(passed: false, done: true, reason: ''),
      );
      await b.finish(
        Duration.zero,
        const Verdict(passed: false, done: true, reason: ''),
      );
    });
  });
}
