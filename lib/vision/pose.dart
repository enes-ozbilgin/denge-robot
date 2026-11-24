import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../config.dart';

/// Bir karede bulunan ArUco işareti.
class Marker {
  const Marker(this.id, this.corners);

  final int id;

  /// Görüntü pikselinde 4 köşe, OpenCV sırasıyla: işaretin kendi
  /// sol-üst, sağ-üst, sağ-alt, sol-alt köşesi (işaret dönünce sıra da döner).
  final List<Offset> corners;

  Offset get center =>
      corners.reduce((a, b) => a + b) / corners.length.toDouble();
}

/// Zemin düzleminde konum (metre). Orijin ID0'ın (zemin işareti) merkezi;
/// x: ID0'ın sağı, y: ID0'ın üst kenarının yönü.
class Pose {
  const Pose(this.x, this.y, this.yaw, {this.height = 0});

  final double x, y;

  /// İşaretin üst kenarının baktığı yön: zemin +y'den saat yönünün tersine,
  /// derece (−180..180). Robot işareti, üst kenarı robotun önüne bakacak
  /// şekilde yapıştırılır.
  final double yaw;

  /// İşaretin zeminden yüksekliği (m). Yaklaşık: görüş açısı tahminine bağlı.
  final double height;

  double distanceTo(Pose o) =>
      math.sqrt(math.pow(x - o.x, 2) + math.pow(y - o.y, 2));

  /// [o]'dan bu poza dönüş: saat yönünün tersi +, −180..180.
  double turnFrom(Pose o) => wrapDeg(yaw - o.yaw);
}

/// Açıyı −180..180 aralığına getirir.
double wrapDeg(double a) => (a + 180) % 360 - 180;

/// Zemin koordinat sistemi: ID0'ın kameraya göre pozu (`solvePnP`).
///
/// Her işaretin konumu kendi 4 köşesinden (`solvePnP`) bulunup bu sisteme
/// çevrilir. Neden ID0'dan homografi değil: 15 cm'lik tek işaretin perspektif
/// bozulması çok küçük; 0,3 px köşe hatası 1 m ötede %15–20 ölçek hatası yapıyor.
/// Odak uzaklığı (yaklaşık bile) bilinince zemin eğimi işaretin en-boy oranından
/// sağlam bulunur: sentetik sahnede gerçek tespitle 1 m → 0,994 m; odak ±%10
/// yanlışken 0,97–1,02 m (test/vision/pose_test.dart).
/// Yön, işaretin x ekseninden alınır: robot tekerlek ekseni etrafında öne/arkaya
/// eğilince bu eksen yatay kalır, yön bozulmaz.
class FloorMap {
  FloorMap._(this._r, this._t, this._focal, this._principal)
    : camera = Offset(-_rtDot(_r, _t, 0), -_rtDot(_r, _t, 1)),
      cameraHeight = -_rtDot(_r, _t, 2);

  /// Zemin → kamera: X_kamera = R·X_zemin + t (R satır sırasıyla 9 eleman).
  final List<double> _r, _t;
  final double _focal;
  final Offset _principal;

  /// Kameranın zemindeki izdüşümü (ayak izi) ve zeminden yüksekliği (m).
  final Offset camera;
  final double cameraHeight;

  /// [corners]: ID0'ın görüntü köşeleri; [focalPx]: odak uzaklığı (piksel);
  /// [principal]: görüntü merkezi. Tespit bozuksa ya da kamera zeminin
  /// altında çıkıyorsa null.
  static FloorMap? fromMarker(
    List<Offset> corners, {
    required double sizeM,
    required double focalPx,
    required Offset principal,
  }) {
    final p = _solveSquare(corners, sizeM, focalPx, principal);
    if (p == null) return null;
    final floor = FloorMap._(p.r, p.t, focalPx, principal);
    return floor.cameraHeight > 0 ? floor : null;
  }

  /// İşaretin zemindeki pozu: merkezi (x, y, yükseklik) ve x ekseninin yönü.
  /// Köşeler bir kareye uymuyorsa (yanlış tespit) null.
  Pose? locate(List<Offset> corners, double sizeM) {
    final m = _solveSquare(corners, sizeM, _focal, _principal);
    if (m == null) return null;
    final d = [for (var i = 0; i < 3; i++) m.t[i] - _t[i]];
    final xAxis = [m.r[0], m.r[3], m.r[6]]; // işaretin x ekseni, kamerada
    return Pose(
      _rtDot(_r, d, 0),
      _rtDot(_r, d, 1),
      math.atan2(_rtDot(_r, xAxis, 1), _rtDot(_r, xAxis, 0)) * 180 / math.pi,
      height: _rtDot(_r, d, 2),
    );
  }
}

/// (Rᵀ·v)[i]: kamera vektörünü zemin koordinatına çevirir.
double _rtDot(List<double> r, List<double> v, int i) =>
    r[i] * v[0] + r[3 + i] * v[1] + r[6 + i] * v[2];

/// Kare işaretin kameraya göre pozu (IPPE_SQUARE). Geri izdüşüm hatası
/// [Config.maxReprojectionPx]'i aşarsa null: köşeler bir kareye uymuyor.
({List<double> r, List<double> t})? _solveSquare(
  List<Offset> corners,
  double sizeM,
  double focal,
  Offset principal,
) {
  final s = sizeM / 2;
  final model = [(-s, s), (s, s), (s, -s), (-s, -s)]; // IPPE_SQUARE sırası
  final obj = cv.Mat.fromVec(
    cv.VecPoint3f.fromList([for (final (x, y) in model) cv.Point3f(x, y, 0)]),
  );
  final img = cv.Mat.fromVec(
    cv.VecPoint2f.fromList([for (final c in corners) cv.Point2f(c.dx, c.dy)]),
  );
  final k = cv.Mat.fromList(3, 3, cv.MatType.CV_64FC1, <double>[
    focal, 0, principal.dx, //
    0, focal, principal.dy,
    0, 0, 1,
  ]);
  final dist = cv.Mat.zeros(1, 5, cv.MatType.CV_64FC1);
  final (ok, rvec, tvec) = cv.solvePnP(
    obj,
    img,
    k,
    dist,
    flags: cv.SOLVEPNP_IPPE_SQUARE,
  );
  final rot = cv.Rodrigues(rvec);
  try {
    if (!ok) return null;
    final r = [
      for (var i = 0; i < 3; i++)
        for (var j = 0; j < 3; j++) rot.atF64(i, i1: j),
    ];
    final t = [for (var i = 0; i < 3; i++) tvec.atF64(i)];
    var err = 0.0;
    for (var i = 0; i < 4; i++) {
      final (x, y) = model[i];
      final cx = r[0] * x + r[1] * y + t[0],
          cy = r[3] * x + r[4] * y + t[1],
          cz = r[6] * x + r[7] * y + t[2];
      if (cz <= 0) return null;
      final u = focal * cx / cz + principal.dx,
          v = focal * cy / cz + principal.dy;
      err += math.pow(u - corners[i].dx, 2) + math.pow(v - corners[i].dy, 2);
    }
    return math.sqrt(err / 4) > Config.maxReprojectionPx ? null : (r: r, t: t);
  } finally {
    for (final m in [obj, img, k, dist, rvec, tvec, rot]) {
      m.dispose();
    }
  }
}

/// Zemin + işaret pozları, kareler boyunca: ID0'ı hatırlar (robot üstünden
/// geçse de), pozları yumuşatır, kaybolan işaretin son konumunu
/// [Config.markerHold] kadar tutar.
class SceneTracker {
  SceneTracker({this.hfovDeg = Config.cameraHfovDeg});

  final double hfovDeg;

  /// ID0 en az bir kez görülene kadar null.
  FloorMap? floor;

  /// Son karede görülüp köşeleri tutarsız olduğu için konumu hesaplanamayanlar.
  final rejected = <int>{};

  List<Offset>? _floorCorners;
  Duration _floorAt = Duration.zero;
  final _tracks = <int, ({Pose pose, Duration at})>{};

  void update(List<Marker> markers, Size image, Duration now) {
    rejected.clear();
    for (final m in markers) {
      if (m.id == Config.markerFloor) _updateFloor(m.corners, image, now);
    }
    final f = floor;
    if (f == null) return;
    for (final m in markers) {
      final size = Config.markerSizeM[m.id];
      if (m.id == Config.markerFloor || size == null) continue;
      final p = f.locate(m.corners, size);
      if (p == null) {
        rejected.add(m.id);
        continue;
      }
      final t = _tracks[m.id];
      _tracks[m.id] = (
        pose: t == null || now - t.at > Config.markerHold
            ? p
            : _blend(t.pose, p, _alpha(now - t.at, Config.poseSmoothing)),
        at: now,
      );
    }
  }

  /// Yumuşatılmış son konum; işaret [Config.markerHold]'dan uzun süredir
  /// görünmüyorsa null.
  Pose? pose(int id, Duration now) {
    final t = _tracks[id];
    return t == null || now - t.at > Config.markerHold ? null : t.pose;
  }

  /// İşaret son birkaç karede görüldü mü (tutulan eski konum değil).
  bool isFresh(int id, Duration now) {
    final t = _tracks[id];
    return t != null && now - t.at <= const Duration(milliseconds: 150);
  }

  void _updateFloor(List<Offset> corners, Size image, Duration now) {
    final prev = _floorCorners;
    // Kamera sabit: köşeler yavaşça ortalanır. Çok kaydıysa tripod oynadı:
    // eskiyle karıştırmadan hemen yenisine geç.
    final jumped =
        prev == null ||
        [for (var i = 0; i < 4; i++) (corners[i] - prev[i]).distance]
            .any((d) => d > Config.floorJumpPx);
    final a = jumped ? 1.0 : _alpha(now - _floorAt, Config.floorSmoothing);
    final c = _floorCorners = [
      for (var i = 0; i < 4; i++)
        jumped ? corners[i] : Offset.lerp(prev[i], corners[i], a)!,
    ];
    _floorAt = now;
    floor =
        FloorMap.fromMarker(
          c,
          sizeM: Config.markerSizeM[Config.markerFloor]!,
          focalPx: image.width / 2 / math.tan(hfovDeg * math.pi / 360),
          principal: image.center(Offset.zero),
        ) ??
        floor;
  }
}

/// Zamana bağlı üstel ortalama katsayısı: kare hızı değişse de aynı yumuşaklık.
double _alpha(Duration dt, Duration tau) =>
    1 - math.exp(-dt.inMicroseconds / tau.inMicroseconds);

Pose _blend(Pose a, Pose b, double k) => Pose(
  a.x + k * (b.x - a.x),
  a.y + k * (b.y - a.y),
  wrapDeg(a.yaw + k * wrapDeg(b.yaw - a.yaw)),
  height: a.height + k * (b.height - a.height),
);
