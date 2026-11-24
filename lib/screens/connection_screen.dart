import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../robot/robot_link.dart';
import '../robot/sim_link.dart';

/// Robot bağlantısı: canlı eğim, şarj, paket hızı; > 2 s sessizlikte kırmızı.
class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  Timer? _refresh;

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
      appBar: AppBar(title: const Text('Robot Bağlantısı')),
      body: conn == null
          ? const Center(
              child: Text(
                'Gerçek BLE bağlantısı T5 ile gelecek.\n'
                'Robotsuz deneme: --dart-define=SIM=1',
                textAlign: TextAlign.center,
              ),
            )
          : _live(conn),
    );
  }

  Widget _live(RobotConnection conn) {
    final h = conn.health, now = conn.now, p = h.last;
    final stale = h.isStale(now);
    final age = h.lastAt == null ? null : now - h.lastAt!;
    final sim = conn.link is SimLink ? conn.link as SimLink : null;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: stale ? scheme.errorContainer : Colors.green.shade100,
          child: ListTile(
            leading: Icon(stale ? Icons.link_off : Icons.link),
            title: Text(stale ? 'Bağlantı koptu (> 2 s veri yok)' : 'Canlı'),
            subtitle: Text(sim != null ? 'Simülasyon modu' : 'BLE'),
          ),
        ),
        _row('Eğim', p == null ? '–' : '${p.pitch.toStringAsFixed(1)}°'),
        _row('Şarj', p == null ? '–' : '%${p.batPct}'),
        _row('Şarj oluyor', p == null ? '–' : (p.charging ? 'Evet' : 'Hayır')),
        _row('Paket hızı', '${h.hz(now).toStringAsFixed(1)} Hz'),
        _row(
          'Son paket',
          age == null
              ? '–'
              : '${(age.inMilliseconds / 1000).toStringAsFixed(1)} s önce',
        ),
        _row('Alınan / kayıp', '${h.received} / ${h.lost}'),
        if (sim != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => setState(() => sim.dropout = !sim.dropout),
            child: Text(
              sim.dropout ? 'Bağlantıyı geri getir' : 'Kopma taklidi',
            ),
          ),
        ],
      ],
    );
  }

  Widget _row(String label, String value) => ListTile(
    dense: true,
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.titleMedium),
  );
}
