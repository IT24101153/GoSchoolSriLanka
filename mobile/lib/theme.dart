import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

// Palette: white surfaces, light blue + dark blue accents, black text. Same tokens as web-admin/src/index.css.
const ink = Color(0xFF0A0A0A);
const muted = Color(0xFF5B6472);
const navy = Color(0xFF12357A);
const sky = Color(0xFF4DA3FF);
const skySoft = Color(0xFFEAF3FF);
const line = Color(0xFFDCE8F8);
const skyTint = Color(0xFFD6E6FF); // avatars and badges, readable on both white and cards
const cloud = Color(0xFFF4F8FE); // card fill

const _font = 'Inter';
const _pill = StadiumBorder();
final _inputBorder = OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none);

final appTheme = ThemeData(
  useMaterial3: true,
  fontFamily: _font,
  scaffoldBackgroundColor: Colors.white,
  colorScheme: const ColorScheme.light(
    primary: navy,
    onPrimary: Colors.white,
    primaryContainer: skySoft,
    onPrimaryContainer: navy,
    secondary: navy,
    onSecondary: Colors.white,
    secondaryContainer: skySoft,
    onSecondaryContainer: navy,
    tertiary: sky,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
    error: ink,
    onError: Colors.white,
    surfaceTint: Colors.transparent,
  ),
  pageTransitionsTheme: PageTransitionsTheme(
    builders: {for (final p in TargetPlatform.values) p: const CupertinoPageTransitionsBuilder()},
  ),
  textTheme: const TextTheme(
    headlineMedium: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.6),
    headlineSmall: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.4),
    titleLarge: TextStyle(fontWeight: FontWeight.w700),
    titleMedium: TextStyle(fontWeight: FontWeight.w600),
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.white,
    foregroundColor: ink,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleTextStyle: TextStyle(fontFamily: _font, fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6, color: ink),
  ),
  cardTheme: CardThemeData(
    color: cloud,
    elevation: 0,
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: cloud,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    border: _inputBorder,
    enabledBorder: _inputBorder,
    focusedBorder: _inputBorder.copyWith(borderSide: const BorderSide(color: navy, width: 1.5)),
    labelStyle: const TextStyle(color: muted),
    floatingLabelStyle: const TextStyle(color: navy),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(64, 52),
      shape: _pill,
      textStyle: const TextStyle(fontFamily: _font, fontSize: 15, fontWeight: FontWeight.w600),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(64, 52),
      foregroundColor: ink,
      side: const BorderSide(color: line),
      shape: _pill,
      textStyle: const TextStyle(fontFamily: _font, fontSize: 15, fontWeight: FontWeight.w600),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(foregroundColor: navy, textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w600)),
  ),
  segmentedButtonTheme: SegmentedButtonThemeData(
    style: SegmentedButton.styleFrom(
      selectedBackgroundColor: navy,
      selectedForegroundColor: Colors.white,
      foregroundColor: ink,
      side: const BorderSide(color: line),
    ),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: Colors.white,
    indicatorColor: skySoft,
    elevation: 0,
    height: 68,
    iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? navy : muted)),
    labelTextStyle: WidgetStateProperty.resolveWith(
      (s) => s.contains(WidgetState.selected)
          ? const TextStyle(fontFamily: _font, fontSize: 12, fontWeight: FontWeight.w600, color: navy)
          : const TextStyle(fontFamily: _font, fontSize: 12, fontWeight: FontWeight.w500, color: muted),
    ),
  ),
  floatingActionButtonTheme: FloatingActionButtonThemeData(
    backgroundColor: navy,
    foregroundColor: Colors.white,
    elevation: 2,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  ),
  snackBarTheme: SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: ink,
    contentTextStyle: const TextStyle(fontFamily: _font, color: Colors.white),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ),
  dialogTheme: DialogThemeData(backgroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28))),
  listTileTheme: const ListTileThemeData(
    iconColor: navy,
    titleTextStyle: TextStyle(fontFamily: _font, fontSize: 15, fontWeight: FontWeight.w600, color: ink),
    subtitleTextStyle: TextStyle(fontFamily: _font, fontSize: 13, height: 1.45, color: muted),
  ),
  expansionTileTheme: const ExpansionTileThemeData(shape: Border(), collapsedShape: Border(), iconColor: navy, textColor: ink),
  progressIndicatorTheme: const ProgressIndicatorThemeData(color: navy),
  dividerTheme: const DividerThemeData(color: line),
);
