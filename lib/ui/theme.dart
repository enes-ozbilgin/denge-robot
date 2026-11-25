import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Koyu tema renkleri — tek kaynak `SPEC-ui-design.md` (kontrastlar orada,
/// `test/ui/contrast_test.dart` korur). Ekran dosyalarında sabit renk yazılmaz.
abstract final class AppColors {
  // Nötrler: katman = yüzey tonu + 1 px çizgi (gölge yok).
  static const bg = Color(0xFF0B0E13);
  static const surface1 = Color(0xFF12161D);
  static const surface2 = Color(0xFF181D26);
  static const surface3 = Color(0xFF212835);
  static const line = Color(0xFF2A3240); // süs: kart kenarı, ayırıcı
  static const lineControl = Color(0xFF606C80); // çerçeveli düğme / çip kenarı
  static const text1 = Color(0xFFE7EBF0);
  static const text2 = Color(0xFF9BA5B4);
  static const text3 = Color(0xFF8893A3);

  // Anlam renkleri: renk / kap / kenar.
  static const ok = Color(0xFF3DD68C);
  static const okContainer = Color(0xFF0F2A1F);
  static const okLine = Color(0xFF1E5A3F);
  static const bad = Color(0xFFFF6B6B);
  static const badContainer = Color(0xFF2E1215);
  static const badLine = Color(0xFF6B2228);
  static const warn = Color(0xFFFFB547);
  static const warnContainer = Color(0xFF2E2310);
  static const warnLine = Color(0xFF6A4D17);

  // Vurgu (camgöbeği, 2026-11-25): birincil düğme, seçim, gösterge.
  static const accent = Color(0xFF2BD4E6);
  static const accentContainer = Color(0xFF0B272D);
  static const ink = Color(0xFF04181C); // vurgu dolgulu düğme yazısı
  static const inkDanger = Color(0xFF1A0606); // Testi Bitir yazısı

  // Kamera: boş kenar, üstündeki çiplerin perdesi (bg %72), işaret halesi (siyah %55).
  static const cameraBg = Color(0xFF000000);
  static const scrim = Color(0xB80B0E13);
  static const markerHalo = Color(0x8C000000);

  /// İşaret renkleri vurgudan bağımsız, sabit; kırmızı/yeşil verilmez.
  static Color marker(int id) => switch (id) {
    0 => text1, // zemin
    1 => accent, // robot
    2 => const Color(0xFFF472B6), // kutu
    3 => const Color(0xFFA78BFA), // istasyon
    _ => text2,
  };
}

/// Sayı ve özel boyutlu yazılar. Canlı sayılar eşit genişlikli: titremez.
abstract final class AppText {
  static const _tnum = [FontFeature.tabularFigures()];
  static const tnum = TextStyle(fontFeatures: _tnum);
  static const timer = TextStyle(
    fontSize: 56,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.5,
    height: 1,
    fontFeatures: _tnum,
  );
  static const verdict = TextStyle(
    fontSize: 40,
    fontWeight: FontWeight.w800,
    letterSpacing: 2,
    height: 1.1,
  );
  static const metric = TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w600,
    height: 1,
    fontFeatures: _tnum,
  );
  static const motion = TextStyle(fontSize: 24, fontWeight: FontWeight.w600);

  /// Bölüm etiketi. Metin kaynakta büyük harf yazılır: `toUpperCase()`
  /// Türkçe i'yi I yapar (EĞİM → EĞIM).
  static const section = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.4,
    color: AppColors.text3,
  );
  static const mono = TextStyle(fontFamily: 'monospace', fontSize: 12);
}

ThemeData appTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.accent,
    onPrimary: AppColors.ink,
    primaryContainer: AppColors.accentContainer,
    onPrimaryContainer: AppColors.accent,
    secondary: AppColors.accent,
    onSecondary: AppColors.ink,
    // Tonal düğme ve seçili çip: nötr yüzey, vurgu değil.
    secondaryContainer: AppColors.surface3,
    onSecondaryContainer: AppColors.text1,
    tertiary: AppColors.warn,
    onTertiary: AppColors.bg,
    error: AppColors.bad,
    onError: AppColors.inkDanger,
    errorContainer: AppColors.badContainer,
    onErrorContainer: AppColors.text1,
    surface: AppColors.bg,
    onSurface: AppColors.text1,
    onSurfaceVariant: AppColors.text2,
    surfaceContainerLowest: AppColors.bg,
    surfaceContainerLow: AppColors.surface1,
    surfaceContainer: AppColors.surface1,
    surfaceContainerHigh: AppColors.surface2,
    surfaceContainerHighest: AppColors.surface3,
    outline: AppColors.lineControl,
    outlineVariant: AppColors.line,
    inverseSurface: AppColors.text1,
    onInverseSurface: AppColors.bg,
    surfaceTint: Colors.transparent,
  );
  final rounded14 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  const buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    canvasColor: AppColors.surface2, // açılır menüler
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.bg,
      foregroundColor: AppColors.text1,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AppColors.text1,
      ),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.surface1,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.surface1,
      surfaceTintColor: Colors.transparent,
      indicatorColor: AppColors.accentContainer,
      height: 80,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.text2,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.text1,
              )
            : const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.text2,
              ),
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface1,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded14,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text1,
        side: const BorderSide(color: AppColors.lineControl),
        minimumSize: const Size(64, 48),
        shape: rounded14,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(48, 48),
        textStyle: buttonText,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surface3,
      contentTextStyle: TextStyle(color: AppColors.text1, fontSize: 14),
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.text2),
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      iconColor: AppColors.text2,
      collapsedIconColor: AppColors.text2,
      shape: Border(),
      collapsedShape: Border(),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.accent,
    ),
  );
}
