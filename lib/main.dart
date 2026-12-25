import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'robot/ble_link.dart';
import 'robot/robot_link.dart';
import 'robot/sim_link.dart';
import 'robot/wifi_link.dart';
import 'screens/calibration_screen.dart';
import 'screens/connection_screen.dart';
import 'screens/history_screen.dart';
import 'screens/test_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Telefon test boyunca tripodda sabit; tek yön = kamera ↔ ekran dönüşümü basit.
  // ponytail: yatay tripod gerekirse (daha geniş görüş) burası ve toPortrait değişir.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Uygulama açılır açılmaz robotu aramaya başlar; sekme değişse de bağlantı sürer.
  robot = RobotConnection(
    simMode
        ? SimLink()
        : bleMode
        ? BleLink()
        : WifiLink(),
  );
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ÇDTP89 İzleme',
      theme: appTheme(),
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
      // Yalnız açık sekme yaşar: kamera, sekmeden çıkınca kapanır (iki ekran
      // kamerayı aynı anda tutmaz). Kalıcı durum (bağlantı) ekranlarda değil, servislerde.
      body: switch (_tab) {
        0 => const ConnectionScreen(),
        1 => const CalibrationScreen(),
        2 => const TestScreen(),
        _ => const HistoryScreen(),
      },
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.sensors_rounded),
              label: 'Bağlantı',
            ),
            NavigationDestination(
              icon: Icon(Icons.center_focus_strong),
              label: 'Kalibrasyon',
            ),
            NavigationDestination(icon: Icon(Icons.play_circle), label: 'Test'),
            NavigationDestination(icon: Icon(Icons.history), label: 'Geçmiş'),
          ],
        ),
      ),
    );
  }
}
