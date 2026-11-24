// ArUco işaretlerini üretir (DICT_4X4_50, ID 0–3).
//
//   dart run tool/make_markers.dart
//
// Çıktı: markers/print_id<N>.svg  → BASKI İÇİN: A4, işaret config.dart'taki gerçek
//                                   ölçüsünde (ID0 15 cm, ID1 9 cm …). Tarayıcıda açıp
//                                   "Ölçek: %100 / Gerçek boyut" ile yazdırın;
//                                   sayfadaki 10 cm cetveli ölçerek doğrulayın.
//        markers/aruco_id<N>.png  → ekranda göstermek için
//        markers/sheet_0-3.png    → ekrandan hızlı deneme (2×2)
import 'dart:io';

import 'package:cdtp79_app/config.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

const _side = 600, _margin = 100, _label = 120;
const _names = {0: 'zemin', 1: 'robot', 2: 'kutu', 3: 'istasyon'};

cv.Mat _tile(int id) {
  final marker = cv.arucoGenerateImageMarker(
    cv.PredefinedDictionaryType.DICT_4X4_50,
    id,
    _side,
    1,
  );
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

const _mount = {
  0: 'zemine düz yapıştırın',
  1: 'robotun üstüne düz; ÜST kenar robotun önüne baksın',
  2: 'kutunun üstüne düz',
  3: 'istasyona düz (yatay ya da dik duvara, yan yatırmadan)',
};

/// A4 (mm) sayfa: işaret gerçek ölçüsünde, altında 10 cm baskı cetveli.
String _svg(int id) {
  final bits = cv.arucoGenerateImageMarker(
    cv.PredefinedDictionaryType.DICT_4X4_50,
    id,
    6, // 4×4 veri + 1 hücre kenarlık: hücre başına 1 piksel
    1,
  );
  final side = Config.markerSizeM[id]! * 1000, cell = side / 6;
  final x0 = (210 - side) / 2, y0 = 40.0;
  final cells = StringBuffer();
  for (var r = 0; r < 6; r++) {
    for (var c = 0; c < 6; c++) {
      if (bits.at<int>(r, c) == 0) {
        cells.write(
          '<rect x="${x0 + c * cell}" y="${y0 + r * cell}" '
          'width="${cell + 0.05}" height="${cell + 0.05}"/>',
        );
      }
    }
  }
  bits.dispose();
  final ruler = y0 + side + 30;
  return '''
<svg xmlns="http://www.w3.org/2000/svg" width="210mm" height="297mm" viewBox="0 0 210 297" font-family="sans-serif" text-anchor="middle">
<rect width="210" height="297" fill="white"/>
<text x="105" y="${y0 - 6}" font-size="6">▲ ÜST</text>
<g fill="black">$cells</g>
<text x="105" y="${y0 + side + 10}" font-size="7">ID $id – ${_names[id]} – ${(side / 10).toStringAsFixed(1)} cm</text>
<text x="105" y="${y0 + side + 17}" font-size="4.5">${_mount[id]}</text>
<line x1="55" y1="$ruler" x2="155" y2="$ruler" stroke="black" stroke-width="0.4"/>
<line x1="55" y1="${ruler - 3}" x2="55" y2="${ruler + 3}" stroke="black" stroke-width="0.4"/>
<line x1="155" y1="${ruler - 3}" x2="155" y2="${ruler + 3}" stroke="black" stroke-width="0.4"/>
<text x="105" y="${ruler + 8}" font-size="4.5">Bu çizgi tam 10 cm olmalı (yazdırırken ölçek %100 / gerçek boyut)</text>
</svg>
''';
}

void main() {
  Directory('markers').createSync();
  for (var id = 0; id < 4; id++) {
    File('markers/print_id$id.svg').writeAsStringSync(_svg(id));
  }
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
  stdout.writeln('markers/ klasörüne 4 SVG (baskı) + 5 PNG yazıldı.');
}
