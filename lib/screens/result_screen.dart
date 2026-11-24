import 'package:material_ui/material_ui.dart';

/// Geçti/kaldı, ölçülen değerler, Doğrula. Dolduran: T10, T12.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test Sonucu')),
      body: const Center(child: Text('Sonuç T10/T12 ile gelecek')),
    );
  }
}
