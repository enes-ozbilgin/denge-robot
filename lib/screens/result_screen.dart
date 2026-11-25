import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../recording/ledger.dart';
import '../recording/report.dart';
import '../tasks/evaluator.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Geçti/kaldı, gerekçe, ölçülen değerler; Doğrula tüm hash zincirini yeniden
/// hesaplar. Uygulamada sonucu düzenleme yolu yoktur (S6).
class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.kind,
    required this.verdict,
    required this.duration,
    this.direction,
    this.start,
    this.folder,
  });

  final TaskKind kind;
  final Direction? direction;
  final Verdict verdict;
  final Duration duration;

  /// Testin başladığı an (duvar saati); bilinmiyorsa satır gösterilmez.
  final DateTime? start;

  /// Testin kayıt klasörü (video + log.jsonl); kayıt alınamadıysa null.
  final String? folder;

  @override
  Widget build(BuildContext context) {
    final dir = direction, start = this.start, folder = this.folder;
    final measured = verdict.measured.entries.toList();
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: const Text('Test Sonucu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: [
          VerdictBanner(passed: verdict.passed, reason: verdict.reason),
          gap,
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                _row(
                  taskIcon(kind),
                  'Görev',
                  '${kind.label}${dir == null ? '' : ' · ${dir.label}'}',
                ),
                if (start != null) ...[
                  const Divider(),
                  _row(
                    Icons.calendar_today_rounded,
                    'Başlangıç',
                    formatDate(start),
                  ),
                ],
                const Divider(),
                _row(
                  Icons.schedule_rounded,
                  'Test süresi',
                  '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s',
                ),
              ],
            ),
          ),
          if (measured.isNotEmpty) ...[
            const SizedBox(height: 16),
            const SectionLabel('ÖLÇÜMLER'),
            const SizedBox(height: 8),
            for (var i = 0; i < measured.length; i += 2) ...[
              if (i > 0) gap,
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (j, m) in measured.skip(i).take(2).indexed) ...[
                      if (j > 0) const SizedBox(width: 12),
                      Expanded(
                        child: MetricTile(
                          label: measureLabels[m.key]?.$1 ?? m.key,
                          value: m.value.toStringAsFixed(2),
                          unit: measureLabels[m.key]?.$2 ?? '',
                        ),
                      ),
                    ],
                    // Tek kalan ölçüm yarım genişlikte dursun.
                    if (measured.length - i == 1) ...[
                      const SizedBox(width: 12),
                      const Expanded(child: SizedBox()),
                    ],
                  ],
                ),
              ),
            ],
          ],
          gap,
          _recordCard(folder),
          if (folder != null) ...[
            gap,
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: () => verifyAndShow(context, Directory(folder).parent),
              icon: const Icon(Icons.verified_user_rounded),
              label: const Text('Doğrula (tüm kayıtlar)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _openReport(context),
              icon: const Icon(Icons.open_in_browser_rounded),
              label: const Text('Raporu tarayıcıda aç'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.text3),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(fontSize: 14, color: AppColors.text2),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppText.tnum.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    ),
  );

  /// Klasör adı, içindeki dosyalar, mühür satırı. Kayıt alınamadıysa "Kayıt yok".
  Widget _recordCard(String? folder) {
    const mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      color: AppColors.text2,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: folder == null
            ? const Row(
                children: [
                  Icon(
                    Icons.folder_off_rounded,
                    size: 18,
                    color: AppColors.text3,
                  ),
                  SizedBox(width: 8),
                  Text('Kayıt yok', style: TextStyle(color: AppColors.text2)),
                ],
              )
            : FutureBuilder(
                future: Directory(folder)
                    .list()
                    .map(
                      (e) => e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
                    )
                    .toList()
                    .then((names) => names..sort()),
                builder: (context, snap) {
                  final names = snap.data ?? const <String>[];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.folder_rounded,
                            size: 18,
                            color: AppColors.text3,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'tests/${folder.split(RegExp(r'[/\\]')).last}',
                              style: mono,
                            ),
                          ),
                        ],
                      ),
                      if (names.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final n in names)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface2,
                                  border: Border.all(color: AppColors.line),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(n, style: mono),
                              ),
                          ],
                        ),
                      ],
                      if (names.contains('result.json')) ...[
                        const SizedBox(height: 10),
                        const Row(
                          children: [
                            Icon(
                              Icons.verified_user_rounded,
                              size: 16,
                              color: AppColors.ok,
                            ),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'SHA-256 ile mühürlendi, zincire eklendi',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.text2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
      ),
    );
  }

  /// report.html'i tarayıcıda açar: uygulama klasörü başka uygulamalara kapalı,
  /// bu yüzden önbelleğe kopyalanıp FileProvider ile paylaşılır (MainActivity).
  Future<void> _openReport(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final src = File('$folder/report.html');
      if (!await src.exists()) {
        throw 'bu testte report.html yok (T13 öncesi kayıt)';
      }
      final out = Directory('${(await getTemporaryDirectory()).path}/reports');
      await out.create(recursive: true);
      final name = folder!.split(RegExp(r'[/\\]')).last;
      final copy = await src.copy('${out.path}/$name.html');
      await const MethodChannel('cdtp79/open').invokeMethod('html', copy.path);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Rapor açılamadı: $e')));
    }
  }
}

/// Tüm zinciri yeniden hesaplar ve sonucu pencerede gösterir (Sonuç ve Geçmiş).
Future<void> verifyAndShow(BuildContext context, Directory tests) async {
  // Videolar yüzlerce MB: hesap ayrı isolate'te (arayüz ve telemetri akmaya
  // devam eder). Bu sırada kapatılamayan pencere: beklendiği belli olsun,
  // düğmeye tekrar basılıp hesap katlanmasın.
  final navigator = Navigator.of(context, rootNavigator: true);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Text(
                  'Doğrulanıyor… tüm dosyaların SHA-256 özeti yeniden '
                  'hesaplanıyor',
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  ({int tests, List<String> problems}) r;
  try {
    r = await Isolate.run(() => verifyLedger(tests));
  } catch (e) {
    r = (tests: 0, problems: ['Doğrulama çalışmadı: $e']);
  }
  navigator.pop();
  if (!context.mounted) return;
  final ok = r.problems.isEmpty;
  final (fg, _, _) = toneColors(ok ? Tone.ok : Tone.bad);
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(
        ok ? Icons.check_circle_rounded : Icons.gpp_bad_rounded,
        color: fg,
        size: 40,
      ),
      title: Text(
        ok ? 'TEMİZ: ${r.tests} test' : '${r.problems.length} sorun',
        style: TextStyle(color: fg, fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: ok
            ? const Text('Tüm dosyalar ve zincir kayıt anındaki haliyle aynı.')
            : Text(
                r.problems.join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Tamam'),
        ),
      ],
    ),
  );
}
