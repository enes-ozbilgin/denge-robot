import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'pose.dart';

export 'pose.dart' show Marker;

/// `DICT_4X4_50` işaretlerini 8-bit gri ton karelerde bulur.
///
/// Tek bir tampon kareler arasında tekrar kullanılır: aynı anda yalnız bir
/// [detect] çağrısı olmalı (çağıran, önceki bitmeden yeni kare vermez).
class ArucoTracker {
  final _detector = cv.ArucoDetector.create(
    cv.ArucoDictionary.predefined(cv.PredefinedDictionaryType.DICT_4X4_50),
    // Köşeleri alt-piksele inceltir: zemin haritası (T6) ID0'ın 4 köşesinden
    // 1 m öteye uzatıldığı için köşe hatası büyür. 1 = CORNER_REFINE_SUBPIX.
    cv.ArucoDetectorParameters.empty()..cornerRefinementMethod = 1,
  );
  cv.Mat? _buffer;
  int _width = 0;

  /// [gray]: satır başına [stride] bayt (≥ [width]). Android'de son satırın
  /// dolgusu olmayabilir, yani `gray.length < stride * height` geçerlidir.
  Future<List<Marker>> detect(
    Uint8List gray, {
    required int width,
    required int height,
    int? stride,
  }) async {
    stride ??= width;
    _width = width;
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

  /// Son işlenen karenin JPEG'i (gri ton, sensör yönünde; dolgu sütunları
  /// hariç). Video kaydı yoksa yedek kanıt. [detect] sürerken çağrılmamalı.
  Uint8List? encodeJpeg({int quality = 70}) {
    final buf = _buffer;
    if (buf == null) return null;
    final roi = _width == buf.cols
        ? buf
        : buf.region(cv.Rect(0, 0, _width, buf.rows));
    final params = cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, quality]);
    try {
      final (ok, bytes) = cv.imencode('.jpg', roi, params: params);
      return ok ? bytes : null;
    } finally {
      params.dispose();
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
