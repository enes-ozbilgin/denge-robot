import 'package:material_ui/material_ui.dart';

import 'screens/calibration_screen.dart';
import 'screens/connection_screen.dart';
import 'screens/history_screen.dart';
import 'screens/test_screen.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ÇDTP79 İzleme',
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
      home: const _Home(),
    );
  }
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack: sekme değişince ekranlar (kamera, bağlantı) yaşamaya devam eder.
      body: IndexedStack(
        index: _tab,
        children: const [
          ConnectionScreen(),
          CalibrationScreen(),
          TestScreen(),
          HistoryScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bluetooth), label: 'Bağlantı'),
          NavigationDestination(icon: Icon(Icons.center_focus_strong), label: 'Kalibrasyon'),
          NavigationDestination(icon: Icon(Icons.play_circle), label: 'Test'),
          NavigationDestination(icon: Icon(Icons.history), label: 'Geçmiş'),
        ],
      ),
    );
  }
}
