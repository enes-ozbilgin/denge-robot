import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'report.dart';

// Kurcalama kanıtı (S6): her test klasöründe `result.json` klasördeki tüm
// dosyaların SHA-256'sını tutar; `tests/ledger.jsonl` her satırda bir testin
// `result.json` özetini ve bir önceki satırın özetini tutar. Tek byte değişikliği,
// eklenen/silinen dosya, silinen test ya da satır Doğrula'da görünür.
// ponytail: anahtarsız zincir — tüm zinciri baştan hesaplayan biri ya da son
// testi satırıyla birlikte silen biri yakalanmaz; gerekirse son özet rapora/jüriye
// yazılır (dış çapa) ya da HMAC'e geçilir.

const _resultName = 'result.json';
const _ledgerName = 'ledger.jsonl';

String _hex(List<int> bytes) => sha256.convert(bytes).toString();
Future<String> _hashFile(File f) async =>
    (await sha256.bind(f.openRead()).first).toString();
String _base(String path) => path.split(RegExp(r'[/\\]')).last;

/// [dir] altındaki dosyalar (result.json hariç): göreli yol → SHA-256.
Future<Map<String, String>> _hashDir(Directory dir) async {
  final out = <String, String>{};
  await for (final e in dir.list(recursive: true)) {
    if (e is! File) continue;
    final rel = e.path.substring(dir.path.length + 1).replaceAll(r'\', '/');
    if (rel != _resultName) out[rel] = await _hashFile(e);
  }
  return Map.fromEntries(
    out.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
  );
}

Future<List<String>> _ledgerLines(File f) async => await f.exists()
    ? [
        for (final l in await f.readAsLines())
          if (l.isNotEmpty) l,
      ]
    : const [];

/// Testi mühürler: `report.html` yazılır, sonra `result.json` (= [result] +
/// rapor dahil dosya özetleri) ve onun özeti üst klasördeki `ledger.jsonl`'e zincirlenir.
Future<void> seal(Directory dir, Map<String, Object?> result) async {
  final files = await _hashDir(dir);
  final report = File('${dir.path}/report.html');
  await report.writeAsString(
    renderReport(_base(dir.path), {...result, 'dosyalar': files}),
    flush: true,
  );
  files['report.html'] = await _hashFile(report);
  final resultFile = File('${dir.path}/$_resultName');
  await resultFile.writeAsString(
    jsonEncode({...result, 'dosyalar': files}),
    flush: true,
  );
  final ledger = File('${dir.parent.path}/$_ledgerName');
  final prev = (await _ledgerLines(ledger)).lastOrNull;
  final line = jsonEncode({
    'test': _base(dir.path),
    'result': await _hashFile(resultFile),
    'onceki': prev == null ? null : _hex(utf8.encode(prev)),
  });
  await ledger.writeAsString('$line\n', mode: FileMode.append, flush: true);
}

/// Zinciri ve her testin dosyalarını yeniden hesaplar. [problems] boşsa temiz.
Future<({int tests, List<String> problems})> verifyLedger(
  Directory base,
) async {
  final lines = await _ledgerLines(File('${base.path}/$_ledgerName'));
  final problems = <String>[];
  final listed = <String>{};
  String? prev;
  for (final line in lines) {
    final expectedPrev = prev == null ? null : _hex(utf8.encode(prev));
    prev = line;
    final Object? entry;
    try {
      entry = jsonDecode(line);
    } on FormatException {
      problems.add('ZİNCİR KIRIK: okunamayan satır');
      continue;
    }
    if (entry case {'test': String name, 'result': String resultHash}) {
      listed.add(name);
      if ((entry as Map)['onceki'] != expectedPrev) {
        problems.add('ZİNCİR KIRIK: $name öncesi');
      }
      problems.addAll(
        await _checkTest(Directory('${base.path}/$name'), name, resultHash),
      );
    } else {
      problems.add('ZİNCİR KIRIK: okunamayan satır');
    }
  }
  if (await base.exists()) {
    final unlisted =
        await base
              .list()
              .where((e) => e is Directory)
              .map((e) => _base(e.path))
              .where((n) => !listed.contains(n))
              .toList()
          ..sort();
    problems.addAll(unlisted.map((n) => 'KAYITSIZ: $n'));
  }
  return (tests: lines.length, problems: problems);
}

Future<List<String>> _checkTest(
  Directory dir,
  String name,
  String resultHash,
) async {
  if (!await dir.exists()) return ['EKSİK: $name'];
  final resultFile = File('${dir.path}/$_resultName');
  if (!await resultFile.exists()) return ['BOZUK: $name ($_resultName yok)'];
  if (await _hashFile(resultFile) != resultHash) {
    return ['BOZUK: $name ($_resultName)'];
  }
  // Özet tuttuysa içerik bizim yazdığımızdır: alan tipleri güvenilir.
  final expected = Map<String, String>.from(
    (jsonDecode(await resultFile.readAsString()) as Map)['dosyalar'] as Map,
  );
  final actual = await _hashDir(dir);
  return [
    for (final MapEntry(:key, :value) in expected.entries)
      if (!actual.containsKey(key))
        'BOZUK: $name ($key yok)'
      else if (actual[key] != value)
        'BOZUK: $name ($key)',
    for (final key in actual.keys)
      if (!expected.containsKey(key)) 'BOZUK: $name ($key fazla)',
  ];
}
