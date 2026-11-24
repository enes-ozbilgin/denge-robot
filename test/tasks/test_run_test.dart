import 'package:cdtp79_app/tasks/evaluator.dart';
import 'package:cdtp79_app/tasks/test_run.dart';
import 'package:cdtp79_app/vision/pose.dart';
import 'package:flutter_test/flutter_test.dart';

Duration _s(double v) => Duration(milliseconds: (v * 1000).round());

void main() {
  test(
    'kronometre Başlat anından sayar; örnek zamanları testin başına göre',
    () {
      final run = TestRun(TaskKind.staticBalance, startedAt: _s(100));
      expect(run.elapsed(_s(112.5)), _s(12.5));
      run.record(
        _s(101),
        robot: const Pose(0, 0, 0),
        pitch: 1,
        telemetryAge: _s(0.1),
      );
      expect(run.samples.single.t, _s(1));
    },
  );

  test('statik denge 30 s dolunca kendiliğinden biter ve geçer', () {
    final run = TestRun(TaskKind.staticBalance, startedAt: Duration.zero);
    for (var t = 0.0; t <= 29.9; t += 0.1) {
      run.record(
        _s(t),
        robot: const Pose(0, 0, 0),
        pitch: 1,
        telemetryAge: _s(0.1),
      );
    }
    expect(run.verdict.done, isFalse);
    run.record(
      _s(30),
      robot: const Pose(0, 0, 0),
      pitch: 1,
      telemetryAge: _s(0.1),
    );
    expect(run.verdict.done, isTrue);
    expect(run.verdict.passed, isTrue);
  });

  test('yönlendirmede seçilen yön kullanılır', () {
    final run = TestRun(
      TaskKind.guidance,
      direction: Direction.backward,
      startedAt: Duration.zero,
    );
    for (var t = 0.0; t <= 9; t += 0.1) {
      final y = 1.0 * (t.clamp(0, 5) / 5);
      run.record(_s(t), robot: Pose(0, y, 0), pitch: 1, telemetryAge: _s(0.1));
    }
    expect(run.verdict.passed, isFalse);
    expect(run.verdict.reason, contains('yanlış yön'));
  });
}
