import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// ألوان ثمار، مأخوذة من شعار أفنار (كحلي وبرتقالي).
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.border,
    required this.divider,
    required this.text,
    required this.muted,
    required this.primary,
    required this.onPrimary,
    required this.hero,
    required this.heroMuted,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.success,
    required this.avatarBg,
    required this.warnBg,
    required this.warnFg,
    required this.soonBg,
    required this.soonFg,
    required this.okBg,
    required this.okFg,
    required this.neutralBg,
    required this.neutralFg,
    required this.dangerBg,
    required this.dangerFg,
    required this.logoHouses,
  });

  final Color bg, surface, border, divider, text, muted;
  final Color primary, onPrimary, hero, heroMuted;
  final Color accent, onAccent, accentText, success, avatarBg;
  final Color warnBg, warnFg, soonBg, soonFg, okBg, okFg, neutralBg, neutralFg, dangerBg, dangerFg;
  final Color logoHouses;

  static const light = AppPalette(
    bg: Color(0xFFF4F6FA),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE3E8F0),
    divider: Color(0xFFEEF1F6),
    text: Color(0xFF0F1B2D),
    muted: Color(0xFF5B6778),
    primary: Color(0xFF0B3A6E),
    onPrimary: Color(0xFFFFFFFF),
    hero: Color(0xFF0B3A6E),
    heroMuted: Color(0xFFC9D6E8),
    accent: Color(0xFFF07A1A),
    onAccent: Color(0xFF1A0E03),
    accentText: Color(0xFF9A4A0B),
    success: Color(0xFF0B7A55),
    avatarBg: Color(0xFFE8EEF7),
    warnBg: Color(0xFFFFE6D2),
    warnFg: Color(0xFF8A3F06),
    soonBg: Color(0xFFFFF5CC),
    soonFg: Color(0xFF6B5300),
    okBg: Color(0xFFE3F4EC),
    okFg: Color(0xFF0B6346),
    neutralBg: Color(0xFFEEF1F6),
    neutralFg: Color(0xFF3D4A5C),
    dangerBg: Color(0xFFFDE2E1),
    dangerFg: Color(0xFF9B1C1C),
    logoHouses: Color(0xFF0B3A6E),
  );

  static const dark = AppPalette(
    bg: Color(0xFF0B1220),
    surface: Color(0xFF141D2F),
    border: Color(0xFF24304A),
    divider: Color(0xFF1E2940),
    text: Color(0xFFE8EDF5),
    muted: Color(0xFF9AA7BA),
    primary: Color(0xFF8DB8F0),
    onPrimary: Color(0xFF0B1220),
    hero: Color(0xFF17457E),
    heroMuted: Color(0xFFC9D6E8),
    accent: Color(0xFFF07A1A),
    onAccent: Color(0xFF1A0E03),
    accentText: Color(0xFFFFB27A),
    success: Color(0xFF4FD1A1),
    avatarBg: Color(0xFF1C2A45),
    warnBg: Color(0xFF3A2414),
    warnFg: Color(0xFFFFB27A),
    soonBg: Color(0xFF332B12),
    soonFg: Color(0xFFF2D06B),
    okBg: Color(0xFF123326),
    okFg: Color(0xFF6FDCB0),
    neutralBg: Color(0xFF1E2940),
    neutralFg: Color(0xFFB7C2D3),
    dangerBg: Color(0xFF3B1517),
    dangerFg: Color(0xFFFF9C9C),
    logoHouses: Color(0xFFE8EDF5),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) =>
      (other is AppPalette && t >= 0.5) ? other : this;
}

extension PaletteX on BuildContext {
  AppPalette get palette => Theme.of(this).extension<AppPalette>()!;
}

ThemeData buildTheme(Brightness brightness, {bool googleFonts = true}) {
  final p = brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF0B3A6E),
      brightness: brightness,
      primary: p.primary,
      onPrimary: p.onPrimary,
      secondary: p.accent,
      onSecondary: p.onAccent,
      surface: p.surface,
      onSurface: p.text,
    ),
    scaffoldBackgroundColor: p.bg,
    extensions: [p],
  );
  final text = (googleFonts ? GoogleFonts.ibmPlexSansArabicTextTheme(base.textTheme) : base.textTheme)
      .apply(bodyColor: p.text, displayColor: p.text);

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: p.bg,
      foregroundColor: p.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: p.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: p.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.divider, space: 1, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border(p.border),
      enabledBorder: border(p.border),
      focusedBorder: border(p.primary, 2),
      errorBorder: border(p.dangerFg),
      focusedErrorBorder: border(p.dangerFg, 2),
      labelStyle: TextStyle(color: p.muted),
      hintStyle: TextStyle(color: p.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: brightness == Brightness.dark ? p.hero : p.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.primary,
        minimumSize: const Size(0, 50),
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: p.accent,
      foregroundColor: p.onAccent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.surface,
      indicatorColor: p.avatarBg,
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 11,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? p.primary : p.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? p.primary : p.muted,
          )),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
