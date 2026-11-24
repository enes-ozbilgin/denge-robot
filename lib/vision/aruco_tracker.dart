import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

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

/// `DICT_4X4_50` işaretlerini 8-bit gri ton karelerde bulur.
///
/// Tek bir tampon kareler arasında tekrar kullanılır: aynı anda yalnız bir
/// [detect] çağrısı olmalı (çağıran, önceki bitmeden yeni kare vermez).
class ArucoTracker {
  final _detector = cv.ArucoDetector.create(
    cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_4X4_50),
    cv.ArucoDetectorParameters.empty(),
  );
  cv.Mat? _buffer;

  /// [gray]: satır başına [stride] bayt (≥ [width]). Android'de son satırın
  /// dolgusu olmayabilir, yani `gray.length < stride * height` geçerlidir.
  Future<List<Marker>> detect(
    Uint8List gray, {
    required int width,
    required int height,
    int? stride,
  }) async {
    stride ??= width;
    var buf = _buffer;
    if (buf == null || buf.rows != height || buf.cols != stride) {
      buf?.dispose();
      buf = _buffer = cv.Mat.zeros(height, stride, cv.MatType.CV_8UC1);
    }
    // Tek blok kopya (memcpy hızında). Kısa son satırın eksik kısmı dolgu
    // sütunlarına denk gelir; ROI dışında kaldığı için önemsiz.
    buf.data.setRange(0, math.min(gray.length, stride * height), gray);

    final roi = stride == width
        ? buf
        : buf.region(cv.Rect(0, 0, width, height));
    final (corners, ids, rejected) = await _detector.detectMarkersAsync(roi);
    try {
      final idList = ids.toList();
      final cornerList = corners.toList();
      return [
        for (var i = 0; i < idList.length; i++)
          Marker(idList[i], [for (final p in cornerList[i]) Offset(p.x, p.y)]),
      ];
    } finally {
      corners.dispose();
      ids.dispose();
      rejected.dispose();
      if (!identical(roi, buf)) roi.dispose();
    }
  }

  void dispose() {
    _detector.dispose();
    _buffer?.dispose();
  }
}

/// Son 1 saniyede işlenen kare sayısı (= anlık fps).
class FpsCounter {
  final _stamps = Queue<Duration>();

  int tick(Duration now) {
    _stamps.addLast(now);
    while (now - _stamps.first >= const Duration(seconds: 1)) {
      _stamps.removeFirst();
    }
    return _stamps.length;
  }
}

/// Sensör yönündeki görüntü pikseli [p]'yi, dik (portrait) tutulan telefon
/// ekranında 0..1 aralığına çevirir. [sensorOrientation]: görüntüyü dik
/// göstermek için saat yönünde kaç derece döndürmek gerektiği (kameranın verdiği).
Offset toPortrait(Offset p, Size image, int sensorOrientation) {
  final x = p.dx / image.width, y = p.dy / image.height;
  return switch (sensorOrientation) {
    90 => Offset(1 - y, x),
    180 => Offset(1 - x, 1 - y),
    270 => Offset(y, 1 - x),
    _ => Offset(x, y),
  };
}
