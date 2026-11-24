import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cdtp79_app/config.dart';
import 'package:cdtp79_app/vision/aruco_tracker.dart';
import 'package:cdtp79_app/vision/pose.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

typedef _V3 = (double, double, double);

_V3 _sub(_V3 a, _V3 b) => (a.$1 - b.$1, a.$2 - b.$2, a.$3 - b.$3);
double _dot(_V3 a, _V3 b) => a.$1 * b.$1 + a.$2 * b.$2 + a.$3 * b.$3;
_V3 _cross(_V3 a, _V3 b) => (
  a.$2 * b.$3 - a.$3 * b.$2,
  a.$3 * b.$1 - a.$1 * b.$3,
  a.$1 * b.$2 - a.$2 * b.$1,
);
_V3 _unit(_V3 a) {
  final n = math.sqrt(_dot(a, a));
  return (a.$1 / n, a.$2 / n, a.$3 / n);
}

/// Tripoddaki telefonun iğne deliği modeli: [eye]'dan [target]'a bakar.
/// Zemin koordinatı: z yukarı; görüntü: x sağ, y aşağı.
class _Cam {
  _Cam({this.f = 540, this.eye = (0, -1.6, 1.2), _V3 target = (0, 0.4, 0)}) {
    fwd = _unit(_sub(target, eye));
    right = _unit(_cross(fwd, (0, 0, 1)));
    down = _cross(fwd, right);
  }

  final double f;
  final size = const Size(720, 480); // ResolutionPreset.medium, sensör yönünde
  final _V3 eye;
  late final _V3 fwd, right, down;

  Offset project(_V3 p) {
    final d = _sub(p, eye);
    final z = _dot(d, fwd);
    return Offset(
      f * _dot(d, right) / z + size.width / 2,
      f * _dot(d, down) / z + size.height / 2,
    );
  }

  /// [size] kenarlı işaretin 4 köşesi (OpenCV sırası: sol-üst, sağ-üst, sağ-alt,
  /// sol-alt). [yawDeg]: üst kenarın yönü, zemin +y'den saat yönünün tersine.
  /// [pitchDeg]: işaretin kendi x ekseni etrafında eğimi (robotun öne eğilmesi).
  List<Offset> marker(
    double x,
    double y,
    double h,
    double size,
    double yawDeg, {
    double pitchDeg = 0,
  }) {
    final a = yawDeg * math.pi / 180, p = pitchDeg * math.pi / 180;
    final ex = (math.cos(a), math.sin(a), 0.0);
    final ey = (
      -math.sin(a) * math.cos(p),
      math.cos(a) * math.cos(p),
      math.sin(p),
    );
    final s = size / 2;
    return [
      for (final (u, v) in [(-s, s), (s, s), (s, -s), (-s, -s)])
        project((
          x + u * ex.$1 + v * ey.$1,
          y + u * ex.$2 + v * ey.$2,
          h + u * ex.$3 + v * ey.$3,
        )),
    ];
  }
}

final _s0 = Config.markerSizeM[Config.markerFloor]!;
final _s1 = Config.markerSizeM[Config.markerRobot]!;

FloorMap _floor(_Cam cam, {double? focal, List<Offset>? corners}) =>
    FloorMap.fromMarker(
      corners ?? cam.marker(0, 0, 0, _s0, 0),
      sizeM: _s0,
      focalPx: focal ?? cam.f,
      principal: cam.size.center(Offset.zero),
    )!;

/// Beyaz tuvale işaretleri perspektifle çizer (gerçek tespit için sentetik kare).
Uint8List _render(_Cam cam, Map<int, List<Offset>> markers) {
  final w = cam.size.width.toInt(), h = cam.size.height.toInt();
  var canvas = cv.Mat.fromList(
    h,
    w,
    cv.MatType.CV_8UC1,
    List.filled(w * h, 255),
  );
  for (final MapEntry(key: id, value: corners) in markers.entries) {
    const n = 200;
    final bitmap = cv.arucoGenerateImageMarker(
      cv.PredefinedDictionaryType.DICT_4X4_50,
      id,
      n,
      1,
    );
    final src = cv.VecPoint2f.fromList([
      cv.Point2f(-0.5, -0.5),
      cv.Point2f(n - 0.5, -0.5),
      cv.Point2f(n - 0.5, n - 0.5),
      cv.Point2f(-0.5, n - 0.5),
    ]);
    final dst = cv.VecPoint2f.fromList([
      for (final c in corners) cv.Point2f(c.dx, c.dy),
    ]);
    final m = cv.getPerspectiveTransform2f(src, dst);
    final warped = cv.warpPerspective(bitmap, m, (
      w,
      h,
    ), borderValue: cv.Scalar.white);
    final merged = cv.min(canvas, warped);
    for (final mat in [canvas, bitmap, m, warped]) {
      mat.dispose();
    }
    canvas = merged;
  }
  final bytes = Uint8List.fromList(canvas.data);
  canvas.dispose();
  return bytes;
}

void main() {
  group('FloorMap (ID0 pozu, solvePnP)', () {
    test('kameranın zemindeki izi ve yüksekliği bulunur', () {
      final floor = _floor(_Cam());
      expect(floor.camera.dx, closeTo(0, 1e-3));
      expect(floor.camera.dy, closeTo(-1.6, 1e-3));
      expect(floor.cameraHeight, closeTo(1.2, 1e-3));
    });

    test('yükseltilmiş yatay işaret: x, y, yön ve yükseklik', () {
      final cam = _Cam();
      final p = _floor(cam).locate(cam.marker(0.3, 0.5, 0.2, _s1, 30), _s1)!;
      expect(p.x, closeTo(0.3, 1e-3));
      expect(p.y, closeTo(0.5, 1e-3));
      expect(p.yaw, closeTo(30, 0.1));
      expect(p.height, closeTo(0.2, 1e-3));
    });

    test('1 m itme ve 90° dönüş; odak uzaklığı ±%10 yanlışken %5 içinde', () {
      final cam = _Cam();
      for (final (k, tol, turnTol) in [
        (1.0, 2e-3, 0.1),
        (0.9, 0.05, 2.0),
        (1.1, 0.05, 2.0),
      ]) {
        final floor = _floor(cam, focal: cam.f * k);
        final a = floor.locate(cam.marker(-0.3, 0.2, 0.25, _s1, 0), _s1)!;
        // (−0.3, 0.2) → (0.3, 1.0): |(0.6, 0.8)| = 1 m, hem yana hem derine.
        final b = floor.locate(cam.marker(0.3, 1.0, 0.25, _s1, 90), _s1)!;
        expect(b.distanceTo(a), closeTo(1.0, tol), reason: 'k=$k');
        expect(b.turnFrom(a), closeTo(90, turnTol), reason: 'k=$k');
      }
    });

    test('robot öne 15° eğilse de yön ve konum bozulmaz', () {
      final cam = _Cam();
      // Kameraya yandan giden robot: eğim, görüş yönüne göre en kötü açıda.
      for (final pitch in [-15.0, 15.0]) {
        final p = _floor(cam)
            .locate(cam.marker(0.2, 0.6, 0.3, _s1, 90, pitchDeg: pitch), _s1)!;
        expect(p.yaw, closeTo(90, 0.5), reason: 'eğim $pitch°');
        expect(p.x, closeTo(0.2, 5e-3), reason: 'eğim $pitch°');
        expect(p.y, closeTo(0.6, 5e-3), reason: 'eğim $pitch°');
      }
    });

    test(
      'duvara dik ama düz yapıştırılmış işaretin (istasyon) konumu da doğru',
      () {
        final cam = _Cam();
        final p = _floor(cam)
            .locate(cam.marker(-0.2, 0.9, 0.12, _s1, 0, pitchDeg: 90), _s1)!;
        expect(p.x, closeTo(-0.2, 5e-3));
        expect(p.y, closeTo(0.9, 5e-3));
        expect(p.height, closeTo(0.12, 0.01));
      },
    );

    test('bozuk köşeli (yanlış tespit) işaret reddedilir', () {
      final cam = _Cam();
      final corners = cam.marker(0.3, 0.5, 0.2, _s1, 30);
      corners[1] += const Offset(12, -9);
      expect(_floor(cam).locate(corners, _s1), isNull);
    });
  });

  group('SceneTracker', () {
    final cam = _Cam();
    Marker floorMarker([Offset shift = Offset.zero]) => Marker(
      Config.markerFloor,
      [for (final c in cam.marker(0, 0, 0, _s0, 0)) c + shift],
    );
    Marker robot(double x, double y, double yaw) =>
        Marker(Config.markerRobot, cam.marker(x, y, 0.2, _s1, yaw));
    Duration ms(int v) => Duration(milliseconds: v);

    test('ID0 görülmeden konum yok; görülünce robot konumu verilir', () {
      final t = SceneTracker(hfovDeg: _hfov(cam));
      t.update([robot(0.3, 0.5, 0)], cam.size, Duration.zero);
      expect(t.floor, isNull);
      expect(t.pose(Config.markerRobot, Duration.zero), isNull);

      t.update([floorMarker(), robot(0.3, 0.5, 0)], cam.size, ms(33));
      final p = t.pose(Config.markerRobot, ms(33))!;
      expect(p.x, closeTo(0.3, 1e-3));
      expect(p.y, closeTo(0.5, 1e-3));
    });

    test(
      'ID0 sonradan görünmese de (robot üstünden geçti) zemin hatırlanır',
      () {
        final t = SceneTracker(hfovDeg: _hfov(cam))
          ..update([floorMarker()], cam.size, Duration.zero)
          ..update([robot(0.3, 0.5, 0)], cam.size, ms(33));
        expect(t.pose(Config.markerRobot, ms(33))!.x, closeTo(0.3, 1e-3));
      },
    );

    test('işaret 0,5 s kaybolursa son konum tutulur, sonra bırakılır', () {
      final t = SceneTracker(hfovDeg: _hfov(cam))
        ..update([floorMarker(), robot(0.3, 0.5, 0)], cam.size, Duration.zero);
      expect(t.pose(Config.markerRobot, ms(450)), isNotNull);
      expect(t.isFresh(Config.markerRobot, ms(450)), isFalse);
      expect(t.pose(Config.markerRobot, ms(600)), isNull);
    });

    test('yön yumuşatması ±180° sınırında sarmalanır (0°\'a kaymaz)', () {
      final t = SceneTracker(hfovDeg: _hfov(cam));
      for (var i = 0; i < 10; i++) {
        final yaw = i.isEven ? 178.0 : -178.0;
        t.update([floorMarker(), robot(0.3, 0.5, yaw)], cam.size, ms(33 * i));
      }
      expect(t.pose(Config.markerRobot, ms(300))!.yaw.abs(), greaterThan(175));
    });

    test('tripod oynarsa zemin hemen yenilenir, eski konuma karışmaz', () {
      final t = SceneTracker(hfovDeg: _hfov(cam))
        ..update([floorMarker()], cam.size, Duration.zero)
        ..update([floorMarker(const Offset(60, 0))], cam.size, ms(33));
      // Zemin işareti görüntüde 60 px kaydı: yeni zemine göre robot, ID0'ın
      // 60 px solunda görünen bir şey değil; ID0'ın kendisi orijinde kalmalı.
      final p = t.floor!.locate(floorMarker(const Offset(60, 0)).corners, _s0)!;
      expect(p.x, closeTo(0, 1e-3));
      expect(p.y, closeTo(0, 1e-3));
    });
  });

  group('Sentetik sahne + gerçek ArUco tespiti', () {
    late ArucoTracker detector;
    setUp(() => detector = ArucoTracker());
    tearDown(() => detector.dispose());

    // Tripod 1,3 m yukarıda, alana ~50° yukarıdan bakıyor. Tespitin rahat olması
    // için kutu işareti de 15 cm (ölçek, işaret boyutundan bağımsız sınanıyor).
    final cam = _Cam(f: 700, eye: (0, -0.6, 1.3), target: (0, 0.4, 0));
    const box = 0.15;

    Future<Pose> measure(double x, double y, double yaw) async {
      final scene = {
        Config.markerFloor: cam.marker(0, 0, 0, _s0, 0),
        Config.markerRobot: cam.marker(x, y, 0.15, box, yaw),
      };
      for (final c in scene.values.expand((c) => c)) {
        expect(
          (Offset.zero & cam.size).deflate(5).contains(c),
          isTrue,
          reason: 'işaret köşesi görüntü dışında: $c',
        );
      }
      final found = await detector.detect(
        _render(cam, scene),
        width: cam.size.width.toInt(),
        height: cam.size.height.toInt(),
      );
      final byId = {for (final m in found) m.id: m};
      expect(byId.keys, containsAll(scene.keys));
      final floor = _floor(cam, corners: byId[Config.markerFloor]!.corners);
      return floor.locate(byId[Config.markerRobot]!.corners, box)!;
    }

    test('kutu 1 m itilip 90° döndürülünce 1 m ve 90° okunur', () async {
      final a = await measure(-0.3, 0.2, 0);
      final b = await measure(0.3, 1.0, 90);
      expect(a.x, closeTo(-0.3, 0.03));
      expect(a.y, closeTo(0.2, 0.03));
      expect(a.yaw, closeTo(0, 3));
      expect(b.distanceTo(a), closeTo(1.0, 0.03));
      expect(b.turnFrom(a), closeTo(90, 3));
    });
  });
}

/// [cam]'in odak uzaklığına karşılık gelen yatay görüş açısı.
double _hfov(_Cam cam) =>
    2 * math.atan(cam.size.width / 2 / cam.f) * 180 / math.pi;
