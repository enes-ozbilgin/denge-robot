import 'package:cdtp79_app/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2 kontrast oranı.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

void main() {
  const surfaces = {
    'bg': AppColors.bg,
    'surface1': AppColors.surface1,
    'surface2': AppColors.surface2,
    'surface3': AppColors.surface3,
  };

  void expectAtLeast(
    double min,
    Map<String, Color> fgs,
    Map<String, Color> bgs,
  ) {
    for (final MapEntry(key: f, value: fg) in fgs.entries) {
      for (final MapEntry(key: b, value: bg) in bgs.entries) {
        expect(contrast(fg, bg), greaterThanOrEqualTo(min), reason: '$f / $b');
      }
    }
  }

  test('metin ve anlam renkleri her yüzeyde ≥ 4.5:1 (UI3)', () {
    expectAtLeast(4.5, {
      'text1': AppColors.text1,
      'text2': AppColors.text2,
      'text3': AppColors.text3,
      'ok': AppColors.ok,
      'bad': AppColors.bad,
      'warn': AppColors.warn,
      'accent': AppColors.accent,
    }, surfaces);
  });

  test('anlam rengi ve birincil metin kendi kabında ≥ 4.5:1', () {
    for (final (name, fg, container) in [
      ('ok', AppColors.ok, AppColors.okContainer),
      ('bad', AppColors.bad, AppColors.badContainer),
      ('warn', AppColors.warn, AppColors.warnContainer),
      ('accent', AppColors.accent, AppColors.accentContainer),
    ]) {
      expect(contrast(fg, container), greaterThanOrEqualTo(4.5), reason: name);
      expect(
        contrast(AppColors.text1, container),
        greaterThanOrEqualTo(4.5),
        reason: 'text1 / $name kabı',
      );
    }
  });

  test('dolgulu düğme yazısı ≥ 4.5:1', () {
    expect(
      contrast(AppColors.ink, AppColors.accent),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(AppColors.inkDanger, AppColors.bad),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('kontrol kenarı (çerçeveli düğme, çip) ≥ 3:1 — surface3 üstünde kullanılmaz', () {
    expectAtLeast(
      3,
      {'lineControl': AppColors.lineControl},
      {
        'bg': AppColors.bg,
        'surface1': AppColors.surface1,
        'surface2': AppColors.surface2,
      },
    );
  });

  test('tema koyu: zemin, birincil ve hata renkleri token\'lardan', () {
    final t = appTheme();
    expect(t.brightness, Brightness.dark);
    expect(t.scaffoldBackgroundColor, AppColors.bg);
    expect(t.colorScheme.primary, AppColors.accent);
    expect(t.colorScheme.onPrimary, AppColors.ink);
    expect(t.colorScheme.error, AppColors.bad);
    expect(t.colorScheme.onSurface, AppColors.text1);
  });
}
