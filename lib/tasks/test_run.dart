import '../vision/pose.dart';
import 'evaluator.dart';

/// Bir test koşusu: "Testi Başlat"tan itibaren örnekleri toplar, kararı verir.
class TestRun {
  TestRun(this.kind, {this.direction, required this.startedAt});

  final TaskKind kind;

  /// Yalnız [TaskKind.guidance] için: jürinin seçtiği komut.
  final Direction? direction;

  /// "Testi Başlat"a basılan an (kamera saatinde).
  final Duration startedAt;

  final samples = <Sample>[];

  Duration elapsed(Duration now) => now - startedAt;

  void record(
    Duration now, {
    Pose? robot,
    Pose? box,
    Pose? station,
    double? pitch,
    bool? charging = false,
    Duration? telemetryAge,
  }) => samples.add(
    Sample(
      now - startedAt,
      robot: robot,
      box: box,
      station: station,
      pitch: pitch,
      charging: charging,
      telemetryAge: telemetryAge,
    ),
  );

  Verdict get verdict => evaluate(kind, samples, direction: direction);
}
