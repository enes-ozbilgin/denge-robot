import 'package:material_ui/material_ui.dart';

import '../tasks/evaluator.dart';
import 'result_screen.dart';

/// Tüm testlerin listesi. Dolduran: T13.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Test Geçmişi')),
      body: Center(
        // ponytail: T13'te gerçek test listesiyle değişecek yer tutucu.
        child: FilledButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const ResultScreen(
                kind: TaskKind.staticBalance,
                verdict: Verdict(
                  passed: true,
                  done: true,
                  reason: 'Örnek: kayıtlı test yok (T13)',
                ),
                duration: Duration.zero,
              ),
            ),
          ),
          child: const Text('Örnek sonucu aç'),
        ),
      ),
    );
  }
}
