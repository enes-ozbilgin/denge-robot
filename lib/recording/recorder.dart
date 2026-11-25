import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../tasks/evaluator.dart';
import '../vision/pose.dart';
import 'ledger.dart';

const _slugs = {
  TaskKind.staticBalance: 'statik-denge',
  TaskKind.guidance: 'yonlendirme',
  TaskKind.charging: 'sarj',
  TaskKind.integrated: 'butunlesik',
};

String _two(int v) => v.toString().padLeft(2, '0');

/// Test klasörünün adı: `2026-11-24_21-30-05_statik-denge` (sıralanabilir, ASCII).
String testFolderName(DateTime t, TaskKind kind) =>
    '${t.year}-${_two(t.month)}-${_two(t.day)}_'
    '${_two(t.hour)}-${_two(t.minute)}-${_two(t.second)}_${_slugs[kind]}';

/// `log.jsonl`: her satır bir JSON nesnesi; `t` testin başından saniye.
/// Konum 10 Hz'e seyreltilir; telemetri her paket ham haliyle; olaylar anında.
class TestLog {
  TestLog(this._out);

  final StringSink _out;
  Duration _nextPose = Duration.zero;
  static const _posePeriod = Duration(milliseconds: 100); // 10 Hz

  void start(TaskKind kind, Direction? direction, DateTime wallClock) => _line({
    't': 0,
    'olay': 'basla',
    'gorev': kind.name,
    if (direction != null) 'yon': direction.name,
    'saat': wallClock.toIso8601String(),
  });

  void pose(
    Duration t, {
    Pose? robot,
    Pose? box,
    Pose? station,
    String? motion,
    int? fps,
  }) {
    // Sabit çizelge: "son kayıttan 100 ms" kuralı 33 ms'lik karelerde her
    // 4. kareyi alıp 7,5 Hz yapardı. Kare gelmeyen boşluktan sonra yeniden hizala.
    if (t < _nextPose) return;
    _nextPose += _posePeriod;
    if (_nextPose <= t) _nextPose = t + _posePeriod;
    _line({
      't': _sec(t),
      if (robot != null) 'robot': _p(robot),
      if (box != null) 'kutu': _p(box),
      if (station != null) 'istasyon': _p(station),
      'hareket': ?motion,
      'fps': ?fps,
    });
  }

  void telemetry(Duration t, String raw) {
    Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      data = raw; // bozuk satır da kanıttır: olduğu gibi saklanır
    }
    _line({'t': _sec(t), 'telemetri': data});
  }

  void event(Duration t, String name, [Map<String, Object?> data = const {}]) =>
      _line({'t': _sec(t), 'olay': name, ...data});

  void finish(Duration t, Verdict v) => event(t, 'bitis', {
    'gecti': v.passed,
    'gerekce': v.reason,
    'olcum': v.measured,
  });

  void _line(Map<String, Object?> m) => _out.writeln(jsonEncode(m));

  static double _sec(Duration t) => t.inMilliseconds / 1000;
  static double _r(double v, int digits) =>
      double.parse(v.toStringAsFixed(digits));

  /// [x, y, yön]: milimetre ve 0,1° çözünürlük yeterli.
  static List<double> _p(Pose p) => [_r(p.x, 3), _r(p.y, 3), _r(p.yaw, 1)];
}

/// Bir testin klasörü: `<base>/<tarih-saat>_<görev>/` içinde `log.jsonl`,
/// `video.mp4` (ya da yedek `frames/*.jpg`); bitişte `result.json` + zincir (ledger).
class TestRecorder {
  TestRecorder._(
    this.dir,
    this._sink,
    this.log,
    this._kind,
    this._direction,
    this._wallClock,
  );

  final Directory dir;
  final TaskKind _kind;
  final Direction? _direction;
  final DateTime _wallClock;
  final IOSink _sink;
  final TestLog log;
  final _pending = <Future<void>>[];

  static Future<TestRecorder> create(
    Directory base,
    TaskKind kind, {
    Direction? direction,
    required DateTime wallClock,
  }) async {
    final name = testFolderName(wallClock, kind);
    var dir = Directory('${base.path}/$name');
    for (var i = 2; await dir.exists(); i++) {
      dir = Directory('${base.path}/${name}_$i');
    }
    await dir.create(recursive: true);
    final sink = File('${dir.path}/log.jsonl').openWrite();
    return TestRecorder._(dir, sink, TestLog(sink), kind, direction, wallClock)
      ..log.start(kind, direction, wallClock);
  }

  /// Kameranın geçici video dosyasını klasöre taşır (aynı disk: yeniden adlandırma).
  Future<void> saveVideo(String? path) async {
    if (path == null) return;
    final src = File(path), dest = '${dir.path}/video.mp4';
    try {
      await src.rename(dest);
    } on FileSystemException {
      await src.copy(dest); // farklı disk
      await src.delete();
    }
  }

  /// Video yoksa yedek: [t] anındaki kare `frames/<ms>.jpg`.
  Future<void> saveFrame(List<int> jpeg, Duration t) {
    final f = File(
      '${dir.path}/frames/${t.inMilliseconds.toString().padLeft(6, '0')}.jpg',
    );
    final write = f
        .create(recursive: true)
        .then((f) => f.writeAsBytes(jpeg, flush: true));
    _pending.add(write);
    return write;
  }

  /// Bitiş satırını yazar, bekleyen kareleri ve günlüğü diske indirir,
  /// sonra testi mühürler (`result.json` + `ledger.jsonl`).
  Future<void> finish(Duration t, Verdict v) async {
    log.finish(t, v);
    await Future.wait(_pending);
    await _sink.flush();
    await _sink.close();
    await seal(dir, {
      'gorev': _kind.name,
      'yon': ?_direction?.name,
      'baslangic': _wallClock.toIso8601String(),
      'sure_s': t.inMilliseconds / 1000,
      'gecti': v.passed,
      'gerekce': v.reason,
      'olcum': v.measured,
    });
  }
}
