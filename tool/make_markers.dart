// ArUco işaretlerini PNG olarak üretir (DICT_4X4_50, ID 0–3).
//
//   dart run tool/make_markers.dart
//
// Çıktı: markers/aruco_id<N>.png  → tek tek baskı için
//        markers/sheet_0-3.png    → ekrandan hızlı deneme (2×2)
// Not: Gerçek baskı boyutu (cm) T6'da önemli; orada ölçülüp config.dart'a yazılır.
import 'dart:io';

import 'package:opencv_dart/opencv_dart.dart' as cv;

const _side = 600, _margin = 100, _label = 120;
const _names = {0: 'zemin', 1: 'robot', 2: 'kutu', 3: 'istasyon'};

cv.Mat _tile(int id) {
  final marker = cv.arucoGenerateImageMarker(cv.PredefinedDictionaryType.DICT_4X4_50, id, _side, 1);
  // Beyaz kenar boşluğu şart: işaret, etrafı açık renkliyse bulunur.
  final tile = cv.copyMakeBorder(
    marker,
    _margin,
    _margin + _label,
    _margin,
    _margin,
    cv.BORDER_CONSTANT,
    value: cv.Scalar.white,
  );
  cv.putText(
    tile,
    'ID $id - ${_names[id]}',
    cv.Point(_margin, _margin + _side + 90),
    cv.FONT_HERSHEY_SIMPLEX,
    2.2,
    cv.Scalar.black,
    thickness: 4,
  );
  marker.dispose();
  return tile;
}

void main() {
  Directory('markers').createSync();
  final tiles = [for (var id = 0; id < 4; id++) _tile(id)];
  for (final (id, t) in tiles.indexed) {
    cv.imwrite('markers/aruco_id$id.png', t);
  }

  final w = tiles[0].cols, h = tiles[0].rows;
  final sheet = cv.Mat.zeros(2 * h, 2 * w, cv.MatType.CV_8UC1);
  final dst = sheet.data;
  for (final (i, t) in tiles.indexed) {
    final src = t.data, ox = (i % 2) * w, oy = (i ~/ 2) * h;
    for (var y = 0; y < h; y++) {
      final row = (oy + y) * 2 * w + ox;
      dst.setRange(row, row + w, src, y * w);
    }
  }
  cv.imwrite('markers/sheet_0-3.png', sheet);
  stdout.writeln('markers/ klasörüne 5 PNG yazıldı.');
}
