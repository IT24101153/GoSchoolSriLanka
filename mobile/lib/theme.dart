import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

// White cards, dark blue + light blue accents, near-black text. Same tokens as web-admin/src/index.css.
const ink = Color(0xFF0E1B33);
const muted = Color(0xFF566178);
const brand = Color(0xFF1746B5);
const brandDeep = Color(0xFF0D2C7A);
const sky = Color(0xFF8FC2FF);
const tint = Color(0xFFEAF1FF);
const ground = Color(0xFFF4F7FC);
const line = Color(0xFFE1E8F3);
const fieldLine = Color(0xFF8794AA);
const van = Color(0xFFFFC629); // school-van yellow: only for the van itself, its number plate and live markers

/// The phone's own bars at the top and bottom, blended into a light page and into a blue one.
const barsOnLight = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);
const barsOnBlue = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: brand,
  systemNavigationBarIconBrightness: Brightness.light,
);

/// Status colours. Always shown with an icon and words, never colour alone.
enum Tone {
  info(brand, tint),
  good(Color(0xFF0F6B45), Color(0xFFE3F5EC)),
  wait(Color(0xFF7A4F00), Color(0xFFFFF3D1)),
  bad(Color(0xFFB42318), Color(0xFFFDECEA)),
  calm(muted, Color(0xFFEDF1F7));

  const Tone(this.color, this.fill);
  final Color color;
  final Color fill;
}

extension AppText on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;
}

ThemeData appTheme(String languageCode) {
  // Sinhala and Tamil stack marks above and below the letters, so their lines need more room than Latin ones.
  final extra = languageCode == 'en' ? 0.0 : 0.2;
  TextStyle style(double size, FontWeight weight, double height, [Color color = ink]) => TextStyle(
        fontFamily: 'GoogleSans',
        fontSize: size,
        fontWeight: weight,
        height: height + extra,
        letterSpacing: 0,
        color: color,
      );
  final text = TextTheme(
    headlineMedium: style(26, FontWeight.w700, 1.2),
    titleLarge: style(20, FontWeight.w700, 1.25),
    titleMedium: style(16, FontWeight.w600, 1.3),
    titleSmall: style(14, FontWeight.w600, 1.3),
    bodyLarge: style(16, FontWeight.w400, 1.4),
    bodyMedium: style(15, FontWeight.w400, 1.4),
    bodySmall: style(13, FontWeight.w400, 1.4, muted),
    labelLarge: style(15, FontWeight.w600, 1.2),
    labelMedium: style(12, FontWeight.w600, 1.2),
  );
  final button = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 12);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: color, width: width));

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'GoogleSans',
    scaffoldBackgroundColor: ground,
    textTheme: text,
    colorScheme: const ColorScheme.light(
      primary: brand,
      onPrimary: Colors.white,
      primaryContainer: tint,
      onPrimaryContainer: brand,
      secondary: brand,
      onSecondary: Colors.white,
      secondaryContainer: tint,
      onSecondaryContainer: brand,
      tertiary: sky,
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      outline: fieldLine,
      outlineVariant: line,
      error: Color(0xFFB42318),
      onError: Colors.white,
      surfaceTint: Colors.transparent,
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final p in TargetPlatform.values) p: const CupertinoPageTransitionsBuilder()},
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: ground,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: barsOnLight,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: border(fieldLine),
      enabledBorder: border(fieldLine),
      focusedBorder: border(brand, 2),
      errorBorder: border(Tone.bad.color),
      focusedErrorBorder: border(Tone.bad.color, 2),
      errorStyle: style(13, FontWeight.w500, 1.3, Tone.bad.color),
      errorMaxLines: 2,
      hintStyle: style(15, FontWeight.w400, 1.4, muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52), padding: buttonPadding, shape: button, textStyle: text.labelLarge),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: buttonPadding,
        backgroundColor: Colors.white,
        foregroundColor: ink,
        side: const BorderSide(color: Color(0xFFC5D0E2)),
        shape: button,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: brand, minimumSize: const Size(48, 48), shape: button, textStyle: text.labelLarge),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: brand,
        selectedForegroundColor: Colors.white,
        foregroundColor: ink,
        backgroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFFC5D0E2)),
        textStyle: text.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: brand,
      showCheckmark: false,
      side: const BorderSide(color: Color(0xFFC5D0E2)),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      labelStyle: style(14, FontWeight.w500, 1.2),
      secondaryLabelStyle: style(14, FontWeight.w600, 1.2, Colors.white),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: tint,
      elevation: 0,
      height: 68,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? brand : muted)),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? style(12, FontWeight.w700, 1.1, brand) : style(12, FontWeight.w500, 1.1, muted),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: Colors.white,
      indicatorColor: tint,
      selectedIconTheme: const IconThemeData(color: brand),
      unselectedIconTheme: const IconThemeData(color: muted),
      selectedLabelTextStyle: style(13, FontWeight.w700, 1.2, brand),
      unselectedLabelTextStyle: style(13, FontWeight.w500, 1.2, muted),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      contentTextStyle: style(15, FontWeight.w500, 1.35, Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge,
      contentTextStyle: text.bodyLarge,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: brand,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: style(14, FontWeight.w400, 1.4, muted),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: brand, linearTrackColor: line),
    dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
    badgeTheme: BadgeThemeData(backgroundColor: Tone.bad.color, textStyle: style(11, FontWeight.w700, 1.1)),
  );
}
