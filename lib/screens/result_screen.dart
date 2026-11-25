import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../recording/ledger.dart';
import '../recording/report.dart';
import '../tasks/evaluator.dart';
import '../ui/theme.dart';

/// Geçti/kaldı, gerekçe, ölçülen değerler; Doğrula tüm hash zincirini yeniden
/// hesaplar. Uygulamada sonucu düzenleme yolu yoktur (S6).
class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.kind,
    required this.verdict,
    required this.duration,
    this.direction,
    this.folder,
  });

  final TaskKind kind;
  final Direction? direction;
  final Verdict verdict;
  final Duration duration;

  /// Testin kayıt klasörü (video + log.jsonl); kayıt alınamadıysa null.
  final String? folder;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ok = verdict.passed;
    return Scaffold(
      appBar: AppBar(title: const Text('Test Sonucu')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: ok ? AppColors.okContainer : AppColors.badContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(ok ? 'GEÇTİ' : 'KALDI', style: text.displaySmall),
                  const SizedBox(height: 8),
                  Text(verdict.reason, textAlign: .center),
                ],
              ),
            ),
          ),
          ListTile(
            title: const Text('Görev'),
            trailing: Text(
              '${kind.label}${direction == null ? '' : ' · ${direction!.label}'}',
            ),
          ),
          ListTile(
            title: const Text('Test süresi'),
            trailing: Text(
              '${(duration.inMilliseconds / 1000).toStringAsFixed(1)} s',
            ),
          ),
          ListTile(
            title: const Text('Kayıt'),
            subtitle: Text(
              folder == null
                  ? 'yok'
                  : 'tests/${folder!.split(RegExp(r'[/\\]')).last}',
            ),
          ),
          for (final MapEntry(:key, :value) in verdict.measured.entries)
            ListTile(
              title: Text(measureLabels[key]?.$1 ?? key),
              trailing: Text(formatMeasure(key, value)),
            ),
          if (folder != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _verify(context, Directory(folder!).parent),
              icon: const Icon(Icons.verified_user),
              label: const Text('Doğrula (tüm kayıtlar)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _openReport(context),
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Raporu tarayıcıda aç'),
            ),
          ],
        ],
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

  Future<void> _verify(BuildContext context, Directory tests) async {
    // ponytail: ana isolate'te akışla hesaplanır; onlarca uzun video olursa Isolate.run.
    final r = await verifyLedger(tests);
    if (!context.mounted) return;
    final ok = r.problems.isEmpty;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(ok ? Icons.verified : Icons.gpp_bad),
        title: Text(
          ok ? 'TEMİZ: ${r.tests} test' : '${r.problems.length} sorun',
        ),
        content: SingleChildScrollView(
          child: Text(
            ok
                ? 'Tüm dosyalar ve zincir kayıt anındaki haliyle aynı.'
                : r.problems.join('\n'),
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
}
