import 'package:material_ui/material_ui.dart';

/// Görev seçimi, Başlat/Bitir, canlı izleme. Dolduran: T8, T10, T11.
class TestScreen extends StatelessWidget {
  const TestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Görev Testi')),
      body: const Center(child: Text('Test akışı T8/T10 ile gelecek')),
    );
  }
}
