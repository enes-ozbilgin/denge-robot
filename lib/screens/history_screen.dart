import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../recording/report.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'result_screen.dart';

typedef HistoryEntry = ({String name, Directory dir, TestResult? result});

/// Tüm testlerin listesi (en yeni üstte); dokununca o testin Sonuç ekranı.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<HistoryEntry>> _tests = _load();

  static Future<Directory> _dir() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/tests');

  static Future<List<HistoryEntry>> _load() async => loadHistory(await _dir());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Geçmişi'),
        actions: [
          const LinkPill(),
          IconButton(
            tooltip: 'Tüm kayıtları doğrula',
            icon: const Icon(Icons.verified_user_rounded),
            onPressed: () async {
              final dir = await _dir();
              if (context.mounted) await verifyAndShow(context, dir);
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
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
          return RefreshIndicator(
            onRefresh: () async {
              final next = _load();
              setState(() => _tests = next);
              await next;
            },
            child: HistoryList(tests: tests),
          );
        },
      ),
    );
  }
}

/// Özet sayıları + güne göre gruplanmış test satırları. Diskten bağımsız
/// (ekran okur, liste gösterir) ki widget testinde sahte veriyle çizilsin.
class HistoryList extends StatelessWidget {
  const HistoryList({super.key, required this.tests, this.today});

  final List<HistoryEntry> tests;

  /// "BUGÜN / DÜN" için; testte sabitlenir.
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    if (tests.isEmpty) {
      // RefreshIndicator çekilebilsin diye kaydırılabilir.
      return ListView(
        children: const [
          SizedBox(height: 120),
          Icon(Icons.history_rounded, size: 56, color: AppColors.text3),
          SizedBox(height: 12),
          Text(
            'Henüz kayıtlı test yok',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: AppColors.text2),
          ),
        ],
      );
    }
    final now = today ?? DateTime.now();
    final results = [for (final t in tests) ?t.result];
    final passed = results.where((r) => r.verdict.passed).length;
    // Liste en yeni üstte sıralı: gün değişince başlık.
    final rows = <Widget>[];
    String? lastHeader;
    for (final t in tests) {
      final day = dayOf(t);
      final header = day == null ? null : dayHeader(day, now);
      if (header != null && header != lastHeader) {
        lastHeader = header;
        rows.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
            child: SectionLabel(header),
          ),
        );
      }
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _row(context, t),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _count('${results.length}', 'test', null)),
              const SizedBox(width: 8),
              Expanded(child: _count('$passed', 'geçti', Tone.ok)),
              const SizedBox(width: 8),
              Expanded(
                child: _count('${results.length - passed}', 'kaldı', Tone.bad),
              ),
            ],
          ),
        ),
        ...rows,
      ],
    );
  }

  Widget _count(String n, String label, Tone? tone) {
    final fg = tone == null ? AppColors.text1 : toneColors(tone).$1;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(n, style: AppText.metric.copyWith(fontSize: 24, color: fg)),
          const SizedBox(height: 4),
          Row(
            children: [
              if (tone != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: AppColors.text2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, HistoryEntry t) {
    final r = t.result;
    final tone = r == null
        ? Tone.warn
        : r.verdict.passed
        ? Tone.ok
        : Tone.bad;
    final (fg, bg, _) = toneColors(tone);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              r == null ? Icons.warning_amber_rounded : taskIcon(r.kind),
              size: 22,
              color: fg,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r == null
                      ? t.name
                      : '${r.kind.label}'
                            '${r.direction == null ? '' : ' · ${r.direction!.label}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: r == null
                      ? const TextStyle(fontFamily: 'monospace', fontSize: 13)
                      : const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                ),
                const SizedBox(height: 3),
                Text(
                  r == null
                      ? 'yarım kalmış ya da bozuk'
                      : '${formatDate(r.start).split(' ').last} · '
                            '${(r.duration.inMilliseconds / 1000).toStringAsFixed(1)} s',
                  style: AppText.tnum.copyWith(
                    fontSize: 13,
                    color: AppColors.text2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(
            tone,
            r == null
                ? 'SONUÇ YOK'
                : r.verdict.passed
                ? 'GEÇTİ'
                : 'KALDI',
          ),
          if (r != null) ...[
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.text3,
            ),
          ],
        ],
      ),
    );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: r == null
          ? content // sonucu yok: açılacak bir şey yok
          : InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ResultScreen(
                    kind: r.kind,
                    direction: r.direction,
                    verdict: r.verdict,
                    duration: r.duration,
                    start: r.start,
                    folder: t.dir.path,
                  ),
                ),
              ),
              child: content,
            ),
    );
  }
}

/// Satırın günü: sonuçtan, yoksa klasör adından.
DateTime? dayOf(HistoryEntry t) => t.result?.start ?? folderTime(t.name);

/// `2026-11-24_21-02-11_sarj` → 24.11.2026 21:02:11; uymazsa null.
DateTime? folderTime(String name) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})')
      .firstMatch(name);
  if (m == null) return null;
  final v = [for (var i = 1; i <= 6; i++) int.parse(m[i]!)];
  return DateTime(v[0], v[1], v[2], v[3], v[4], v[5]);
}

/// "BUGÜN · 25.11.2026", "DÜN · 24.11.2026", ya da "02.11.2026".
/// Büyük harf kaynakta yazılır (`toUpperCase` Türkçe İ'yi bozar).
String dayHeader(DateTime day, DateTime today) {
  final date = formatDate(day).split(' ').first;
  final d = DateTime(day.year, day.month, day.day);
  final t = DateTime(today.year, today.month, today.day);
  if (d == t) return 'BUGÜN · $date';
  // Takvim günüyle: yaz saati geçişinde 24 saat farkı yanıltır.
  if (d == DateTime(t.year, t.month, t.day - 1)) return 'DÜN · $date';
  return date;
}
