import 'dart:typed_data';

import 'package:cdtp79_app/vision/aruco_tracker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

const _side = 120; // işaret kenarı, piksel

/// Beyaz gri-ton tuvale [markers] (id → sol-üst köşe) basar; satır adımı [stride].
Uint8List _scene(
  Map<int, (int, int)> markers, {
  int width = 640,
  int height = 480,
  int? stride,
}) {
  stride ??= width;
  final canvas = Uint8List(stride * height)..fillRange(0, stride * height, 255);
  for (final MapEntry(key: id, value: (x0, y0)) in markers.entries) {
    final m = cv.arucoGenerateImageMarker(
      cv.PredefinedDictionaryType.DICT_4X4_50,
      id,
      _side,
      1,
    );
    final px = m.data;
    for (var y = 0; y < _side; y++) {
      final row = (y0 + y) * stride + x0;
      canvas.setRange(row, row + _side, px, y * _side);
    }
    m.dispose();
  }
  return canvas;
}

void main() {
  group('ArucoTracker', () {
    late ArucoTracker tracker;
    setUp(() => tracker = ArucoTracker());
    tearDown(() => tracker.dispose());

    test('ID 0 ve ID 1 doğru ID ve konumla bulunur', () async {
      final found = await tracker.detect(
        _scene({0: (100, 100), 1: (400, 250)}),
        width: 640,
        height: 480,
      );

      expect(found.map((m) => m.id).toSet(), {0, 1});
      final m0 = found.firstWhere((m) => m.id == 0);
      expect(m0.corners, hasLength(4));
      expect(m0.center.dx, closeTo(160, 3));
      expect(m0.center.dy, closeTo(160, 3));
      final m1 = found.firstWhere((m) => m.id == 1);
      expect(m1.center.dx, closeTo(460, 3));
      expect(m1.center.dy, closeTo(310, 3));
    });

    test('Android satır dolgusu: stride > width ve son satır kısa', () async {
      const stride = 704;
      final full = _scene({1: (500, 300)}, stride: stride);
      // Android Y düzleminde son satırın dolgusu çoğu zaman yoktur.
      final short = Uint8List.sublistView(full, 0, stride * 479 + 640);

      final found = await tracker.detect(
        short,
        width: 640,
        height: 480,
        stride: stride,
      );

      expect(found.single.id, 1);
      expect(found.single.center.dx, closeTo(560, 3));
      expect(found.single.center.dy, closeTo(360, 3));
    });

    test(
      'son kare JPEG\'e kodlanır (kayıt yedeği), geri açılınca aynı boyut',
      () async {
        expect(tracker.encodeJpeg(), isNull, reason: 'henüz kare yok');
        await tracker.detect(
          _scene({1: (100, 100)}, stride: 704),
          width: 640,
          height: 480,
          stride: 704,
        );
        final jpeg = tracker.encodeJpeg()!;
        expect(jpeg.sublist(0, 2), [0xFF, 0xD8]); // JPEG başlığı
        final back = cv.imdecode(jpeg, cv.IMREAD_GRAYSCALE);
        expect(
          (back.cols, back.rows),
          (640, 480),
        ); // dolgu sütunları dahil değil
        back.dispose();
      },
    );

    test(
      'ardışık karelerde tampon yeniden kullanılır, eski kare sızmaz',
      () async {
        await tracker.detect(_scene({0: (100, 100)}), width: 640, height: 480);
        final found = await tracker.detect(_scene({}), width: 640, height: 480);
        expect(found, isEmpty);
      },
    );
  });

  test('FpsCounter son 1 saniyedeki kareleri sayar', () {
    final fps = FpsCounter();
    var last = 0;
    for (var t = 0; t <= 2000; t += 100) {
      last = fps.tick(Duration(milliseconds: t));
    }
    expect(last, 10); // 10 Hz akış
  });

  group('toPortrait: sensör karesi → dik ekranda 0..1', () {
    const img = Size(640, 480);
    const topRight = Offset(640, 0);

    test('0°: değişmez', () {
      expect(toPortrait(topRight, img, 0), const Offset(1, 0));
    });
    test('90° (tipik arka kamera): görüntünün sağ-üstü ekranın sağ-altı', () {
      expect(toPortrait(topRight, img, 90), const Offset(1, 1));
      expect(toPortrait(const Offset(0, 0), img, 90), const Offset(1, 0));
    });
    test('180°: ters', () {
      expect(toPortrait(topRight, img, 180), const Offset(0, 1));
    });
    test('270°: sağ-üst ekranın sol-üstü', () {
      expect(toPortrait(topRight, img, 270), const Offset(0, 0));
    });
  });
}
