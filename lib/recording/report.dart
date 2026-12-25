import 'dart:convert';
import 'dart:io';

import '../tasks/evaluator.dart';

/// Ölçüm anahtarı → (etiket, birim). Sonuç ekranı ve rapor ortak kullanır.
const measureLabels = {
  'sure_s': ('Süre', 's'),
  'kayma_m': ('Kayma', 'm'),
  'max_egim_deg': ('En büyük eğim', '°'),
  'mesafe_m': ('Mesafe', 'm'),
  'donus_deg': ('Dönüş', '°'),
  'istasyon_mesafe_m': ('İstasyona en yakın', 'm'),
  'sarj_gecikme_s': ('Şarj gecikmesi', 's'),
  'kutu_max_m': ('Kutu–robot en uzak', 'm'),
  'yol_m': ('Başlangıçtan en uzak', 'm'),
};

/// Bir ölçümün ekrandaki hali: `1.00 m`.
String formatMeasure(String key, double v) =>
    '${v.toStringAsFixed(2)} ${measureLabels[key]?.$2 ?? ''}'.trim();

String _two(int v) => v.toString().padLeft(2, '0');

/// `25.11.2026 10:03:05`
String formatDate(DateTime t) =>
    '${_two(t.day)}.${_two(t.month)}.${t.year} '
    '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

/// `result.json`'ın okunmuş hali (Geçmiş ve rapor için).
class TestResult {
  TestResult.fromJson(Map<String, dynamic> j)
    : kind = TaskKind.values.byName(j['gorev'] as String),
      direction = j['yon'] == null
          ? null
          : Direction.values.byName(j['yon'] as String),
      start = DateTime.parse(j['baslangic'] as String),
      duration = Duration(milliseconds: ((j['sure_s'] as num) * 1000).round()),
      verdict = Verdict(
        passed: j['gecti'] as bool,
        done: true,
        reason: j['gerekce'] as String,
        measured: {
          for (final MapEntry(:key, :value)
              in ((j['olcum'] as Map?) ?? const {}).entries)
            key as String: (value as num).toDouble(),
        },
      ),
      files = Map<String, String>.from((j['dosyalar'] as Map?) ?? const {});

  final TaskKind kind;
  final Direction? direction;
  final DateTime start;
  final Duration duration;
  final Verdict verdict;

  /// Dosya → SHA-256 (mühürleme anındaki).
  final Map<String, String> files;
}

/// `report.html`: tarayıcıda açılan, tek dosyalık rapor.
String renderReport(String testName, Map<String, Object?> result) {
  final r = TestResult.fromJson(result);
  final e = const HtmlEscape().convert;
  final ok = r.verdict.passed;
  String row(String k, String v) => '<tr><th>${e(k)}</th><td>${e(v)}</td></tr>';
  return '''<!doctype html>
<html lang="tr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ÇDTP89 Test Raporu — ${e(testName)}</title>
<style>
body{font-family:sans-serif;max-width:42em;margin:1em auto;padding:0 1em;line-height:1.4}
table{border-collapse:collapse;width:100%;margin:.5em 0 1em}
th,td{border:1px solid #ccc;padding:.35em .5em;text-align:left;vertical-align:top}
th{background:#f4f4f4;width:40%}
.karar{padding:.6em 1em;border-radius:6px;color:#fff;background:${ok ? '#2e7d32' : '#c62828'}}
code{word-break:break-all;font-size:.8em}
</style></head><body>
<h1>ÇDTP Grup 89 — Test Raporu</h1>
<div class="karar"><h2>${ok ? 'GEÇTİ' : 'KALDI'}</h2><p>${e(r.verdict.reason)}</p></div>
<table>
${row('Test', testName)}
${row('Görev', r.kind.label)}
${r.direction == null ? '' : row('Komut', r.direction!.label)}
${row('Başlangıç', formatDate(r.start))}
${row('Süre', '${(r.duration.inMilliseconds / 1000).toStringAsFixed(1)} s')}
${[for (final MapEntry(:key, :value) in r.verdict.measured.entries) row(measureLabels[key]?.$1 ?? key, formatMeasure(key, value))].join('\n')}
</table>
<h3>Dosya özetleri (SHA-256)</h3>
<table>
${[for (final MapEntry(:key, :value) in r.files.entries) '<tr><th>${e(key)}</th><td><code>$value</code></td></tr>'].join('\n')}
</table>
<p>Bu rapor, <code>result.json</code> ve <code>ledger.jsonl</code> hash zincirine dahildir.
Uygulamada Geçmiş → test → <b>Doğrula</b> tüm kayıtları yeniden hesaplar.</p>
</body></html>
''';
}

/// `tests/` altındaki tüm test klasörleri, en yeni üstte. `result.json`
/// yoksa ya da okunamıyorsa (yarım kalmış / bozulmuş) [result] null.
Future<List<({String name, Directory dir, TestResult? result})>> loadHistory(
  Directory base,
) async {
  if (!await base.exists()) return const [];
  final dirs = await base.list().where((e) => e is Directory).toList()
    ..sort((a, b) => b.path.compareTo(a.path));
  return [
    for (final d in dirs.cast<Directory>())
      (
        name: d.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
        dir: d,
        result: await _read(File('${d.path}/result.json')),
      ),
  ];
}

Future<TestResult?> _read(File f) async {
  try {
    return TestResult.fromJson(
      jsonDecode(await f.readAsString()) as Map<String, dynamic>,
    );
  } catch (_) {
    return null; // yok ya da bozuk: Doğrula ayrıntıyı söyler
  }
}
