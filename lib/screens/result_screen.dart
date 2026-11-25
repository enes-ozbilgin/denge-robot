import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../recording/ledger.dart';
import '../tasks/evaluator.dart';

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

  static const _units = {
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
            color: ok ? Colors.green.shade100 : Colors.red.shade100,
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
              title: Text(_units[key]?.$1 ?? key),
              trailing: Text(
                '${value.toStringAsFixed(2)} ${_units[key]?.$2 ?? ''}',
              ),
            ),
          if (folder != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _verify(context, Directory(folder!).parent),
              icon: const Icon(Icons.verified_user),
              label: const Text('Doğrula (tüm kayıtlar)'),
            ),
          ],
        ],
      ),
    );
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
