import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../robot/link_health.dart';
import '../robot/robot_link.dart';
import '../robot/sim_link.dart';
import '../tasks/evaluator.dart' show TaskKind;
import 'theme.dart';

/// Görev → ikon (Test, Sonuç, Geçmiş aynı ikonu gösterir).
IconData taskIcon(TaskKind k) => switch (k) {
  TaskKind.staticBalance => Icons.balance_rounded,
  TaskKind.guidance => Icons.navigation_rounded,
  TaskKind.charging => Icons.bolt_rounded,
  TaskKind.integrated => Icons.layers_rounded,
};

/// Durum tonu. Renk tek başına anlam taşımaz: her kullanımda metin/ikon da var.
enum Tone { ok, bad, warn, neutral }

/// (yazı/nokta, kap, kenar)
(Color, Color, Color) toneColors(Tone t) => switch (t) {
  Tone.ok => (AppColors.ok, AppColors.okContainer, AppColors.okLine),
  Tone.bad => (AppColors.bad, AppColors.badContainer, AppColors.badLine),
  Tone.warn => (AppColors.warn, AppColors.warnContainer, AppColors.warnLine),
  Tone.neutral => (AppColors.text2, AppColors.surface2, AppColors.line),
};

enum LinkState { searching, live, lost }

/// Hiç paket gelmediyse aranıyor (kopuk değil), sonra [LinkHealth.isStale].
LinkState linkState(LinkHealth h, Duration now) => h.lastAt == null
    ? LinkState.searching
    : h.isStale(now)
    ? LinkState.lost
    : LinkState.live;

Tone linkTone(LinkState s) => switch (s) {
  LinkState.searching => Tone.neutral,
  LinkState.live => Tone.ok,
  LinkState.lost => Tone.bad,
};

String linkPillText(LinkHealth h, Duration now) => switch (linkState(h, now)) {
  LinkState.searching => 'Aranıyor…',
  LinkState.live => 'Canlı · ${h.hz(now).toStringAsFixed(1)} Hz',
  LinkState.lost =>
    'Koptu · ${((now - h.lastAt!).inMilliseconds / 1000).toStringAsFixed(1)} s',
};

/// Nokta + metin, ton renginde kap ve kenar.
class StatusPill extends StatelessWidget {
  const StatusPill(this.tone, this.text, {super.key});

  final Tone tone;
  final String text;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, line) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: line)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            text,
            style: AppText.tnum.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Üst çubuktaki bağlantı hapı; [robot]'u 500 ms'de bir okur. SİM modunda
/// önünde "SİM" rozeti (jüri simülasyonu gerçek sanmasın). Bağlantı yoksa gizli.
class LinkPill extends StatefulWidget {
  const LinkPill({super.key});

  @override
  State<LinkPill> createState() => _LinkPillState();
}

class _LinkPillState extends State<LinkPill> {
  Timer? _refresh;

  @override
  void initState() {
    super.initState();
    if (robot != null) {
      _refresh = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => setState(() {}),
      );
    }
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final conn = robot;
    if (conn == null) return const SizedBox.shrink();
    final h = conn.health, now = conn.now;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (conn.link is SimLink) ...[
          const StatusPill(Tone.warn, 'SİM'),
          const SizedBox(width: 6),
        ],
        StatusPill(linkTone(linkState(h, now)), linkPillText(h, now)),
      ],
    );
  }
}

/// Etiket, büyük eşit genişlikli değer, ayrı birim, isteğe bağlı alt satır.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit = '',
    this.footer,
  });

  final IconData icon;
  final String label, value, unit;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface1,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: AppColors.text2),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 13, color: AppColors.text2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(child: Text(value, style: AppText.metric)),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    unit,
                    style: AppText.tnum.copyWith(
                      fontSize: 15,
                      color: AppColors.text3,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (footer case final f?) ...[
            const SizedBox(height: 10),
            DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 12, color: AppColors.text3),
              child: f,
            ),
          ],
        ],
      ),
    );
  }
}

/// Kamera üstü çip: koyu perde, köşe 8. Bulanıklık yok (kare hızı).
class HudChip extends StatelessWidget {
  const HudChip(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.scrim,
      borderRadius: BorderRadius.circular(8),
    ),
    child: DefaultTextStyle.merge(
      style: AppText.tnum.copyWith(fontSize: 12, color: AppColors.text1),
      child: child,
    ),
  );
}

/// İşaret renginde çerçeveli kare + numara (kameradaki çerçeveyle aynı renk).
class MarkerBadge extends StatelessWidget {
  const MarkerBadge(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.marker(id);
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border.all(color: c, width: 2),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$id',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }
}

/// Bölüm başlığı. Metin kaynakta büyük harf yazılır (`toUpperCase` Türkçe i'yi bozar).
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: AppText.section);
}
