import 'package:material_ui/material_ui.dart';

/// Sahne kontrolü: hangi ArUco işaretleri görünüyor. Dolduran: T2, T6.
class CalibrationScreen extends StatelessWidget {
  const CalibrationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sahne Kalibrasyonu')),
      body: const Center(child: Text('Kamera T2 ile gelecek')),
    );
  }
}
