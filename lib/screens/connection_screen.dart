import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../robot/ble_link.dart';
import '../robot/robot_link.dart';
import '../robot/sim_link.dart';
import '../ui/theme.dart';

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
        title: const Text('Robot Bağlantısı'),
        actions: [
          if (conn != null)
            IconButton(
              tooltip: 'Tekrar dene',
              icon: const Icon(Icons.refresh),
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
    final stale = h.isStale(now);
    final age = h.lastAt == null ? null : now - h.lastAt!;
    final sim = link is SimLink ? link : null;
    final ble = link is BleLink ? link : null;
    final scheme = Theme.of(context).colorScheme;
    final extras = p == null
        ? ''
        : [
            for (final e in p.raw.entries)
              if (!_known.contains(e.key)) '${e.key}: ${e.value}',
          ].join(' · ');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: stale ? scheme.errorContainer : AppColors.okContainer,
          child: ListTile(
            leading: Icon(stale ? Icons.link_off : Icons.link),
            title: Text(stale ? 'Bağlantı koptu (> 2 s veri yok)' : 'Canlı'),
            subtitle: Text(link.status.value),
          ),
        ),
        if (ble != null && stale)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: FilledButton.tonalIcon(
              onPressed: conn.restart,
              icon: const Icon(Icons.refresh),
              label: const Text('Tekrar dene'),
            ),
          ),
        if (ble?.pickedId case final id?)
          TextButton.icon(
            onPressed: () async {
              await ble!.forget();
              await conn.restart();
            },
            icon: const Icon(Icons.link_off),
            label: Text('Elle seçilen cihazı unut ($id)'),
          ),
        _row('Eğim', p == null ? '–' : '${p.pitch.toStringAsFixed(1)}°'),
        _row('Şarj', p == null ? '–' : '%${p.batPct}'),
        _row('Şarj oluyor', p == null ? '–' : (p.charging ? 'Evet' : 'Hayır')),
        _row('Paket hızı', '${h.hz(now).toStringAsFixed(1)} Hz'),
        _row('Son paket', age == null ? '–' : '${_secs(age)} s önce'),
        _row('Alınan / kayıp', '${h.received} / ${h.lost}'),
        if (h.gaps.isNotEmpty)
          _row(
            '2 s üstü kesinti',
            '${h.gaps.length} kez, en uzun ${_secs(h.gaps.reduce((a, b) => a > b ? a : b))} s',
          ),
        if (extras.isNotEmpty)
          ListTile(
            dense: true,
            title: const Text('Diğer alanlar'),
            subtitle: Text(extras),
          ),
        if (ble != null) ..._nearby(ble),
        if (sim != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => setState(() => sim.dropout = !sim.dropout),
            child: Text(
              sim.dropout ? 'Bağlantıyı geri getir' : 'Kopma taklidi',
            ),
          ),
        ],
        ExpansionTile(
          title: const Text('Tanılama'),
          subtitle: Text(
            'Ayrıştırılamayan satır: ${conn.badLines}'
            '${conn.lastError == null ? '' : ' (son: ${conn.lastError})'}',
          ),
          children: [
            ListTile(
              dense: true,
              title: const Text('Son ham satır'),
              subtitle: SelectableText(
                conn.lastLine ?? '–',
                style: const TextStyle(fontFamily: 'monospace'),
              ),
            ),
            for (final (at, message) in conn.events.reversed.take(15))
              ListTile(
                dense: true,
                leading: Text(_hms(at)),
                title: Text(message),
              ),
          ],
        ),
      ],
    );
  }

  /// Robot adı "CDTP79" içermiyorsa kendiliğinden bağlanılmaz; buradan seçilir.
  List<Widget> _nearby(BleLink ble) {
    final list = ble.nearby.value;
    if (list.isEmpty) return const [];
    return [
      const Padding(
        padding: EdgeInsets.only(top: 16, bottom: 4),
        child: Text('Yakındaki cihazlar (robot bulunamazsa dokunarak seçin)'),
      ),
      for (final r in list.take(10))
        ListTile(
          leading: Icon(
            advertisesUart(r.advertisementData)
                ? Icons.smart_toy
                : Icons.bluetooth,
          ),
          title: Text(deviceLabel(r.device)),
          subtitle: Text(
            '${r.device.remoteId.str} · ${r.rssi} dBm'
            '${advertisesUart(r.advertisementData) ? ' · UART: robot olabilir' : ''}',
          ),
          onTap: () => ble.pick(r.device),
        ),
    ];
  }

  Widget _row(String label, String value) => ListTile(
    dense: true,
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.titleMedium),
  );
}

String _secs(Duration d) => (d.inMilliseconds / 1000).toStringAsFixed(1);

String _hms(DateTime t) => [
  t.hour,
  t.minute,
  t.second,
].map((v) => v.toString().padLeft(2, '0')).join(':');
