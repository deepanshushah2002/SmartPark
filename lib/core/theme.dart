import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colour tokens from the SmartPark design system (Stitch export).
class C {
  static const primary = Color(0xFF001428);
  static const primaryContainer = Color(0xFF0F2942);
  static const onPrimaryContainer = Color(0xFFD1E4FF);
  static const secondary = Color(0xFF0051D5);
  static const secondaryContainer = Color(0xFFDBE1FF);
  static const bg = Color(0xFFF8F9FF);
  static const card = Color(0xFFFFFFFF);
  static const surfaceLow = Color(0xFFEFF4FF);
  static const surfaceMid = Color(0xFFE5EEFF);
  static const surfaceHigh = Color(0xFFDCE9FF);
  static const onSurface = Color(0xFF0B1C30);
  static const onSurfaceVariant = Color(0xFF43474D);
  static const outline = Color(0xFF74777E);
  static const outlineVariant = Color(0xFFC3C6CE);
  static const success = Color(0xFF006E2D);
  static const successDot = Color(0xFF1CA64D);
  static const successContainer = Color(0xFFC5FFC8);
  static const warning = Color(0xFF904D00);
  static const warningDot = Color(0xFFD97707);
  static const warningContainer = Color(0xFFFFDCC3);
  static const error = Color(0xFFBF0715);
  static const errorDot = Color(0xFFE42C2A);
  static const errorContainer = Color(0xFFFFDAD6);
  static const grey = Color(0xFF9AA0A8);
  static const greyContainer = Color(0xFFE0E2EA);
}

const _head = 'Wix Madefor Display';
const _body = 'Instrument Sans';
const _mono = 'Spline Sans Mono';

TextStyle _f(String family, double size, FontWeight w,
        {double? h, double ls = 0, Color color = C.onSurface}) =>
    GoogleFonts.getFont(family,
        fontSize: size,
        fontWeight: w,
        height: h == null ? null : h / size,
        letterSpacing: ls,
        color: color);

/// Text styles from the design system typography scale.
class T {
  static TextStyle display([Color c = C.onSurface]) => _f(_head, 36, FontWeight.w700, h: 44, ls: -0.5, color: c);
  static TextStyle h1([Color c = C.onSurface]) => _f(_head, 28, FontWeight.w700, h: 36, ls: -0.25, color: c);
  static TextStyle h2([Color c = C.onSurface]) => _f(_head, 22, FontWeight.w600, h: 28, ls: -0.15, color: c);
  static TextStyle h3([Color c = C.onSurface]) => _f(_head, 18, FontWeight.w600, h: 24, color: c);
  static TextStyle title([Color c = C.onSurface]) => _f(_body, 16, FontWeight.w600, h: 22, color: c);
  static TextStyle bodyLg([Color c = C.onSurface]) => _f(_body, 16, FontWeight.w400, h: 24, color: c);
  static TextStyle body([Color c = C.onSurface]) => _f(_body, 14, FontWeight.w400, h: 20, color: c);
  static TextStyle small([Color c = C.onSurfaceVariant]) => _f(_body, 12, FontWeight.w400, h: 16, ls: 0.1, color: c);
  static TextStyle label([Color c = C.onSurface]) => _f(_body, 14, FontWeight.w600, h: 20, ls: 0.1, color: c);
  static TextStyle labelSm([Color c = C.onSurfaceVariant]) => _f(_body, 12, FontWeight.w600, h: 16, ls: 0.2, color: c);
  static TextStyle mono([Color c = C.onSurface]) => _f(_mono, 13, FontWeight.w500, h: 18, color: c);
  static TextStyle monoLg([Color c = C.onSurface]) => _f(_mono, 18, FontWeight.w600, h: 24, color: c);
}

const kShadow = [BoxShadow(color: Color(0x0F0B1C30), blurRadius: 8, offset: Offset(0, 2))];
const kShadowDeep = [BoxShadow(color: Color(0x1F0B1C30), blurRadius: 24, offset: Offset(0, 8))];

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.light(
      primary: C.primary,
      onPrimary: Colors.white,
      primaryContainer: C.primaryContainer,
      onPrimaryContainer: C.onPrimaryContainer,
      secondary: C.secondary,
      onSecondary: Colors.white,
      secondaryContainer: C.secondaryContainer,
      onSecondaryContainer: Color(0xFF00174B),
      surface: C.bg,
      onSurface: C.onSurface,
      error: C.error,
      onError: Colors.white,
      outline: C.outline,
      outlineVariant: C.outlineVariant,
    ),
  );
  final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return base.copyWith(
    textTheme: GoogleFonts.getTextTheme(_body, base.textTheme),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: C.primary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: T.h3(C.primary),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        shape: rounded,
        textStyle: T.label(Colors.white),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.primary,
        minimumSize: const Size(64, 48),
        side: const BorderSide(color: C.outlineVariant),
        shape: rounded,
        textStyle: T.label(C.primary),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: C.secondary, textStyle: T.label(C.secondary)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: C.secondaryContainer,
      height: 68,
      labelTextStyle: WidgetStateProperty.all(T.labelSm(C.onSurface)),
    ),
    dividerColor: C.outlineVariant,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: rounded,
      contentTextStyle: T.body(Colors.white),
    ),
  );
}
