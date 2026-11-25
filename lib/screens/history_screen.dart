import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../recording/report.dart';
import '../ui/theme.dart';
import 'result_screen.dart';

typedef _Tests = List<({String name, Directory dir, TestResult? result})>;

/// Tüm testlerin listesi (en yeni üstte); dokununca o testin Sonuç ekranı.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<_Tests> _tests = _load();

  static Future<_Tests> _load() async => loadHistory(
    Directory('${(await getApplicationDocumentsDirectory()).path}/tests'),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test Geçmişi')),
      body: FutureBuilder(
        future: _tests,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Okunamadı: ${snap.error}'));
          }
          final tests = snap.data;
          if (tests == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (tests.isEmpty) {
            return const Center(child: Text('Henüz kayıtlı test yok'));
          }
          return RefreshIndicator(
            onRefresh: () async {
              final next = _load();
              setState(() => _tests = next);
              await next;
            },
            child: ListView.separated(
              itemCount: tests.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) => _tile(context, tests[i]),
            ),
          );
        },
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    ({String name, Directory dir, TestResult? result}) t,
  ) {
    final r = t.result;
    if (r == null) {
      return ListTile(
        leading: const Icon(Icons.help_outline),
        title: Text(t.name),
        subtitle: const Text('Sonuç yok (yarım kalmış ya da bozuk)'),
      );
    }
    final ok = r.verdict.passed;
    return ListTile(
      leading: Icon(
        ok ? Icons.check_circle : Icons.cancel,
        color: ok ? AppColors.ok : AppColors.bad,
      ),
      title: Text(
        '${r.kind.label}${r.direction == null ? '' : ' · ${r.direction!.label}'}',
      ),
      subtitle: Text(
        '${formatDate(r.start)} · '
        '${(r.duration.inMilliseconds / 1000).toStringAsFixed(1)} s',
      ),
      trailing: Text(ok ? 'GEÇTİ' : 'KALDI'),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ResultScreen(
            kind: r.kind,
            direction: r.direction,
            verdict: r.verdict,
            duration: r.duration,
            folder: t.dir.path,
          ),
        ),
      ),
    );
  }
}
