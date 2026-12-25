import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../robot/ble_link.dart';
import '../robot/robot_link.dart';
import '../robot/sim_link.dart';
import '../robot/wifi_link.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Robot bağlantısı: canlı eğim, şarj, paket hızı; > 2 s sessizlikte kırmızı.
/// Robot sözleşmeden saparsa "Tanılama" nedenini gösterir.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  Timer? _refresh;

  /// Telemetrinin zorunlu alanları; geri kalanlar "Diğer alanlar"da gösterilir.
  static const _known = {'t', 'seq', 'pitch', 'bat_pct', 'chg'};

  @override
  void initState() {
    super.initState();
    // Paket gelmese de "son paket yaşı" ve kopma uyarısı ilerlemeli.
    if (robot != null) {
      _refresh = Timer.periodic(
        const Duration(milliseconds: 200),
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
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Flexible(child: Text('Robot Bağlantısı')),
            if (conn?.link is SimLink) ...[
              const SizedBox(width: 8),
              const StatusPill(Tone.warn, 'SİM'),
            ],
          ],
        ),
        actions: [
          if (conn != null)
            IconButton(
              tooltip: 'Tekrar dene',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: conn.restart,
            ),
        ],
      ),
      body: conn == null
          ? const Center(child: Text('Bağlantı başlatılmadı.'))
          : _live(conn),
    );
  }

  Widget _live(RobotConnection conn) {
    final h = conn.health, now = conn.now, p = h.last, link = conn.link;
    final age = h.lastAt == null ? null : now - h.lastAt!;
    final staleS = Config.staleAfter.inSeconds;
    final extras = p == null
        ? const <String>[]
        : [
            for (final e in p.raw.entries)
              if (!_known.contains(e.key)) '${e.key}: ${e.value}',
          ];
    const gap = SizedBox(height: 12);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: [
        _statusCard(conn),
        gap,
        _pair(
          MetricTile(
            icon: Icons.screen_rotation_alt_rounded,
            label: 'Eğim',
            value: p == null ? '–' : p.pitch.toStringAsFixed(1),
            unit: '°',
            footer: _TiltBar(p?.pitch),
          ),
          MetricTile(
            icon: Icons.battery_std_rounded,
            label: 'Şarj',
            value: p?.batPct == null ? '–' : '%${p!.batPct}',
            footer: p != null && p.batPct == null && p.charging == null
                ? const Text('Robot göndermiyor')
                : _ChargeBar(p?.batPct, p?.charging),
          ),
        ),
        gap,
        _pair(
          MetricTile(
            icon: Icons.schedule_rounded,
            label: 'Son paket',
            value: age == null ? '–' : _secs(age),
            unit: age == null ? '' : 's önce',
            footer: Text('kopma eşiği $staleS s'),
          ),
          MetricTile(
            icon: Icons.monitor_heart_rounded,
            label: 'Alınan / kayıp',
            value: '${h.received}',
            unit: '/ ${h.lost}',
            footer: Text(
              h.gaps.isEmpty
                  ? '$staleS s üstü kesinti yok'
                  : '$staleS s üstü kesinti: ${h.gaps.length} kez, '
                        'en uzun ${_secs(h.gaps.reduce((a, b) => a > b ? a : b))} s',
            ),
          ),
        ),
        if (extras.isNotEmpty) ...[gap, _extrasCard(extras)],
        if (link is BleLink) ..._nearby(link),
        gap,
        _diagnostics(conn),
      ],
    );
  }

  /// Büyük durum kartı: canlı / koptu / aranıyor, durum satırı, Hz; SİM'de rozet
  /// ve kopma taklidi, gerçek bağlantıda tekrar dene ve cihaz/adres seçimi.
  Widget _statusCard(RobotConnection conn) {
    final h = conn.health, now = conn.now, link = conn.link;
    final state = linkState(h, now);
    final (fg, bg, line) = toneColors(linkTone(state));
    final sim = link is SimLink ? link : null;
    final ble = link is BleLink ? link : null;
    final wifi = link is WifiLink ? link : null;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(switch (state) {
                    LinkState.live => Icons.sensors_rounded,
                    LinkState.lost => Icons.sensors_off_rounded,
                    LinkState.searching => Icons.search_rounded,
                  }, color: fg),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(switch (state) {
                        LinkState.live => 'CANLI',
                        LinkState.lost => 'BAĞLANTI KOPTU',
                        LinkState.searching => 'ARANIYOR',
                      }, style: AppText.section.copyWith(color: fg)),
                      const SizedBox(height: 3),
                      Text(
                        link.status.value,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(h.hz(now).toStringAsFixed(1), style: AppText.metric),
                    const Text(
                      'Hz',
                      style: TextStyle(fontSize: 12, color: AppColors.text3),
                    ),
                  ],
                ),
              ],
            ),
            if (sim != null) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const StatusPill(Tone.warn, 'SİMÜLASYON'),
                  FilledButton.tonal(
                    onPressed: () => setState(() => sim.dropout = !sim.dropout),
                    child: Text(
                      sim.dropout ? 'Bağlantıyı geri getir' : 'Kopma taklidi',
                    ),
                  ),
                ],
              ),
            ],
            if (sim == null && state != LinkState.live) ...[
              const SizedBox(height: 14),
              FilledButton.tonalIcon(
                onPressed: conn.restart,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tekrar dene'),
              ),
            ],
            if (wifi != null)
              TextButton.icon(
                onPressed: () => _editHost(conn, wifi),
                icon: const Icon(Icons.edit_rounded),
                label: Text('Robot adresi: ${wifi.host ?? 'otomatik'}'),
              ),
            if (ble?.pickedId case final id?)
              TextButton.icon(
                onPressed: () async {
                  await ble!.forget();
                  await conn.restart();
                },
                icon: const Icon(Icons.link_off_rounded),
                label: Text('Elle seçilen cihazı unut ($id)'),
              ),
          ],
        ),
      ),
    );
  }

  /// Robot kendi ağı yerine ev ağına bağlıysa IP'si buradan yazılır.
  Future<void> _editHost(RobotConnection conn, WifiLink wifi) async {
    var text = wifi.host ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Robot adresi'),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            hintText: '192.168.4.1',
            helperText: 'Boş bırakılırsa otomatik bulunur',
          ),
          onChanged: (v) => text = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await wifi.setHost(normalizeHost(text));
    await conn.restart();
  }

  Widget _extrasCard(List<String> extras) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionLabel('DİĞER ALANLAR'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in extras)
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
                  child: Text(
                    e,
                    style: AppText.mono.copyWith(color: AppColors.text2),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  /// Robot adı "CDTP89" içermiyorsa kendiliğinden bağlanılmaz; buradan seçilir.
  List<Widget> _nearby(BleLink ble) {
    final list = ble.nearby.value;
    if (list.isEmpty) return const [];
    return [
      const SizedBox(height: 20),
      const SectionLabel('YAKINDAKİ CİHAZLAR'),
      const SizedBox(height: 4),
      const Text(
        'Robot bulunamazsa dokunarak seçin',
        style: TextStyle(fontSize: 13, color: AppColors.text2),
      ),
      const SizedBox(height: 8),
      for (final r in list.take(10))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: advertisesUart(r.advertisementData)
                  ? const Icon(Icons.smart_toy_rounded, color: AppColors.accent)
                  : const Icon(Icons.bluetooth_rounded),
              title: Text(deviceLabel(r.device)),
              subtitle: Text(
                '${r.device.remoteId.str} · ${r.rssi} dBm'
                '${advertisesUart(r.advertisementData) ? ' · UART: robot olabilir' : ''}',
                style: AppText.mono.copyWith(color: AppColors.text2),
              ),
              onTap: () => ble.pick(r.device),
            ),
          ),
        ),
    ];
  }

  Widget _diagnostics(RobotConnection conn) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      leading: const Icon(Icons.terminal_rounded),
      title: const Text('Tanılama'),
      subtitle: Text(
        'Ayrıştırılamayan satır: ${conn.badLines}'
        '${conn.lastError == null ? '' : ' (son: ${conn.lastError})'}',
        style: const TextStyle(fontSize: 13, color: AppColors.text2),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('SON HAM SATIR'),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.surface2,
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(conn.lastLine ?? '–', style: AppText.mono),
        ),
        const SizedBox(height: 14),
        const SectionLabel('OLAY GÜNLÜĞÜ'),
        const SizedBox(height: 6),
        for (final (at, message) in conn.events.reversed.take(15))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _hms(at),
                  style: AppText.mono.copyWith(color: AppColors.text3),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(message, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// İki metrik kutusu yan yana, boyları eşit.
Widget _pair(Widget a, Widget b) => IntrinsicHeight(
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  ),
);

/// ±[Config.balanceMaxPitchDeg] çubuğunda eğimin yeri; sınır dışıysa uca yapışır, kırmızı.
class _TiltBar extends StatelessWidget {
  const _TiltBar(this.pitch);

  final double? pitch;

  @override
  Widget build(BuildContext context) {
    const lim = Config.balanceMaxPitchDeg;
    final p = pitch;
    return Column(
      children: [
        SizedBox(
          height: 12,
          // LayoutBuilder değil Align: kutular IntrinsicHeight içinde.
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: _track(),
              ),
              const Center(
                child: SizedBox(
                  width: 2,
                  child: ColoredBox(color: AppColors.lineControl),
                ),
              ),
              if (p != null)
                Align(
                  alignment: Alignment((p / lim).clamp(-1.0, 1.0), 0),
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: p.abs() <= lim ? AppColors.ok : AppColors.bad,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('-${lim.round()}°', style: AppText.tnum),
            Text('+${lim.round()}°', style: AppText.tnum),
          ],
        ),
      ],
    );
  }
}

class _ChargeBar extends StatelessWidget {
  const _ChargeBar(this.pct, this.charging);

  final int? pct;
  final bool? charging;

  @override
  Widget build(BuildContext context) {
    final c = charging;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 6,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _track(),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: ((pct ?? 0) / 100).clamp(0.0, 1.0),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.ok,
                    borderRadius: BorderRadius.all(Radius.circular(3)),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (c != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                c ? Icons.bolt_rounded : Icons.power_off_rounded,
                size: 14,
                color: c ? AppColors.accent : AppColors.text3,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  c ? 'Şarj oluyor' : 'Şarj olmuyor',
                  style: TextStyle(
                    color: c ? AppColors.text1 : AppColors.text3,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

Widget _track() => const DecoratedBox(
  decoration: BoxDecoration(
    color: AppColors.line,
    borderRadius: BorderRadius.all(Radius.circular(3)),
  ),
);

String _secs(Duration d) => (d.inMilliseconds / 1000).toStringAsFixed(1);

String _hms(DateTime t) => [
  t.hour,
  t.minute,
  t.second,
].map((v) => v.toString().padLeft(2, '0')).join(':');
