import 'package:material_ui/material_ui.dart';

/// Robot bağlantısı, canlı eğim ve şarj. Dolduran: T4 (sim), T5 (BLE).
class ConnectionScreen extends StatelessWidget {
  const ConnectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Robot Bağlantısı')),
      body: const Center(child: Text('Bağlantı T4/T5 ile gelecek')),
    );
  }
}
