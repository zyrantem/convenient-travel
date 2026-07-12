import 'package:flutter/material.dart';

const _displayFamily = 'Sora';
const _bodyFamily = 'Manrope';

TextStyle sora({
  double? fontSize,
  FontWeight? fontWeight,
  Color? color,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: _displayFamily,
    fontSize: fontSize,
    fontWeight: fontWeight ?? FontWeight.w400,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

class GlideColors {
  final Color bg;
  final Color bg2;
  final Color card;
  final Color card2;
  final Color ink;
  final Color ink2;
  final Color ink3;
  final Color line;
  final Color flow;
  final Color flow2;
  final Color reward;
  final Color choppy;
  final Color hazard;

  const GlideColors({
    required this.bg,
    required this.bg2,
    required this.card,
    required this.card2,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.line,
    required this.flow,
    required this.flow2,
    required this.reward,
    required this.choppy,
    required this.hazard,
  });

  static const light = GlideColors(
    bg: Color(0xFFF5F7FB),
    bg2: Color(0xFFE9F3FF),
    card: Color(0xFFFDFEFF),
    card2: Color(0xFFFFFFFF),
    ink: Color(0xFF101828),
    ink2: Color(0xFF263244),
    ink3: Color(0xFF475467),
    line: Color(0xFFD7E0EA),
    flow: Color(0xFF087CD8),
    flow2: Color(0xFF24C6B7),
    reward: Color(0xFF0F9F78),
    choppy: Color(0xFFE28A18),
    hazard: Color(0xFFD94A5A),
  );

  static const dark = GlideColors(
    bg: Color(0xFF080D18),
    bg2: Color(0xFF101A2C),
    card: Color(0xFF111A2B),
    card2: Color(0xFF17243A),
    ink: Color(0xFFF8FAFC),
    ink2: Color(0xFFE8EEF7),
    ink3: Color(0xFFC2CEDD),
    line: Color(0xFF2A3A52),
    flow: Color(0xFF48B8FF),
    flow2: Color(0xFF51E0CF),
    reward: Color(0xFF57D5A8),
    choppy: Color(0xFFFFBD66),
    hazard: Color(0xFFFF7F91),
  );
}

ThemeData buildGlideTheme(bool isDark) {
  final c = isDark ? GlideColors.dark : GlideColors.light;
  return ThemeData(
    useMaterial3: true,
    brightness: isDark ? Brightness.dark : Brightness.light,
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.flow,
      brightness: isDark ? Brightness.dark : Brightness.light,
      surface: c.card,
    ),
    fontFamily: _bodyFamily,
    textTheme: Typography.material2021().black
        .apply(fontFamily: _bodyFamily, bodyColor: c.ink, displayColor: c.ink)
        .copyWith(
          bodyLarge: TextStyle(
            fontFamily: _bodyFamily,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: c.ink,
          ),
          bodyMedium: TextStyle(
            fontFamily: _bodyFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: c.ink,
          ),
          labelLarge: TextStyle(
            fontFamily: _displayFamily,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: c.ink,
          ),
        ),
    iconTheme: IconThemeData(color: c.ink),
    dividerColor: c.line,
    splashFactory: InkSparkle.splashFactory,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 58),
        textStyle: sora(fontSize: 17, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 54),
        foregroundColor: c.ink,
        side: BorderSide(color: c.line),
        textStyle: sora(fontSize: 15, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: c.flow,
      disabledColor: Colors.transparent,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: sora(color: c.ink, fontWeight: FontWeight.w800),
      secondaryLabelStyle: sora(
        color: Colors.white,
        fontWeight: FontWeight.w900,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    ),
  );
}
