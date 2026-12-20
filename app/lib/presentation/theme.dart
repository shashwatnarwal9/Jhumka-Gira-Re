import 'package:flutter/material.dart';

/// Tokens of the Stitch design system "Jhumka Rose & Coral" (docs/DECISIONS.md #105).
abstract final class AppColors {
  static const primary = Color(0xFFC43B70);
  static const primaryContainer = Color(0xFFE86A9A);
  static const secondary = Color(0xFFC66939);
  static const coral = Color(0xFFE88D5E);
  static const onCoral = Color(0xFF3A3A3A);
  static const background = Color(0xFFFDF9FB);
  static const card = Color(0xFFFFFFFF);
  static const containerLow = Color(0xFFFAF2F6);
  static const container = Color(0xFFF4E8EE);
  static const containerHigh = Color(0xFFEDDDE5);
  static const containerHighest = Color(0xFFE5CFD9);
  static const border = Color(0xFFEEDBE4);
  static const outline = Color(0xFF735F68);
  static const ink = Color(0xFF1E2430);
  static const inkMuted = Color(0xFF4A4448);
  static const success = Color(0xFF15803D);
  static const successContainer = Color(0xFFDCFCE7);
  static const onSuccessContainer = Color(0xFF14532D);
  static const error = Color(0xFFB41340);
  static const errorContainer = Color(0xFFFFE4EA);
}

/// Motion tokens: state change 120 ms ease-out, surfaces 260 ms in / 180 ms out.
abstract final class Motion {
  static const stateChange = Duration(milliseconds: 120);
  static const surfaceEnter = Duration(milliseconds: 260);
  static const surfaceExit = Duration(milliseconds: 180);
  static const enter = Cubic(0.2, 0, 0, 1);
  static const exit = Cubic(0.3, 0, 1, 1);

  /// The system asks for reduced motion: decorative animation is skipped.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

const _heading = 'PlusJakartaSans';
const _body = 'Lato';

/// Spline Sans Mono with tabular figures: times, durations, distances,
/// estimates.
const monoSm = TextStyle(
  fontFamily: 'SplineSansMono',
  fontWeight: FontWeight.w500,
  fontSize: 12,
  height: 14 / 12,
  letterSpacing: 0.2,
  fontFeatures: [FontFeature.tabularFigures()],
);
final TextStyle monoMd = monoSm.copyWith(
  fontSize: 13,
  height: 18 / 13,
  letterSpacing: 0,
);

/// Plus Jakarta Sans for the wordmark and screen headings.
const headingStyle = TextStyle(
  fontFamily: _heading,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.2,
);

const _scheme = ColorScheme(
  brightness: Brightness.light,
  primary: AppColors.primary,
  onPrimary: Colors.white,
  primaryContainer: AppColors.primaryContainer,
  onPrimaryContainer: AppColors.ink,
  secondary: AppColors.secondary,
  onSecondary: Color(0xFF1A1A1A),
  secondaryContainer: AppColors.coral,
  onSecondaryContainer: AppColors.onCoral,
  tertiary: Color(0xFF9B4D8C),
  onTertiary: Colors.white,
  tertiaryContainer: Color(0xFFF7E1F2),
  onTertiaryContainer: AppColors.ink,
  error: AppColors.error,
  onError: Colors.white,
  errorContainer: AppColors.errorContainer,
  onErrorContainer: Color(0xFF510017),
  surface: AppColors.background,
  onSurface: AppColors.ink,
  onSurfaceVariant: AppColors.inkMuted,
  surfaceDim: Color(0xFFF7EDF2),
  surfaceBright: Colors.white,
  surfaceContainerLowest: Colors.white,
  surfaceContainerLow: AppColors.containerLow,
  surfaceContainer: AppColors.container,
  surfaceContainerHigh: AppColors.containerHigh,
  surfaceContainerHighest: AppColors.containerHighest,
  outline: AppColors.outline,
  outlineVariant: AppColors.border,
  inverseSurface: Color(0xFF2D1822),
  onInverseSurface: AppColors.background,
  inversePrimary: Color(0xFFFF99BF),
  surfaceTint: Colors.transparent,
);

final _cardShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(20),
  side: const BorderSide(color: AppColors.border),
);

/// The app theme: restyles every screen from the tokens above.
ThemeData buildTheme() {
  final base = ThemeData(colorScheme: _scheme, fontFamily: _body);
  final t = base.textTheme;
  const label = TextStyle(fontFamily: _body, fontWeight: FontWeight.w700);
  return base.copyWith(
    textTheme: t.copyWith(
      displaySmall: t.displaySmall?.merge(
        headingStyle.copyWith(fontSize: 30, fontWeight: FontWeight.w800),
      ),
      headlineLarge: t.headlineLarge?.merge(
        headingStyle.copyWith(fontSize: 28),
      ),
      headlineMedium: t.headlineMedium?.merge(
        headingStyle.copyWith(fontSize: 24),
      ),
      headlineSmall: t.headlineSmall?.merge(label.copyWith(fontSize: 20)),
      titleLarge: t.titleLarge?.merge(label.copyWith(fontSize: 18)),
      titleMedium: t.titleMedium?.merge(label.copyWith(fontSize: 16)),
      titleSmall: t.titleSmall?.merge(label.copyWith(fontSize: 14)),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 15, height: 22 / 15),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 20 / 14),
      labelLarge: t.labelLarge?.merge(label.copyWith(fontSize: 14)),
      labelMedium: t.labelMedium?.merge(label.copyWith(fontSize: 12)),
      labelSmall: t.labelSmall?.merge(label.copyWith(fontSize: 12)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: _heading,
        fontWeight: FontWeight.w700,
        fontSize: 20,
        color: AppColors.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        textStyle: label.copyWith(fontSize: 14, letterSpacing: 0.2),
        animationDuration: Motion.stateChange,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const StadiumBorder(),
        minimumSize: const Size(0, 48),
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.border),
        textStyle: label.copyWith(fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: const StadiumBorder(),
        textStyle: label.copyWith(fontSize: 14),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      shape: StadiumBorder(),
      elevation: 3,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: _cardShape,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
      backgroundColor: Colors.white,
      selectedColor: AppColors.primary,
      labelStyle: label.copyWith(fontSize: 12, color: AppColors.inkMuted),
      secondaryLabelStyle: label.copyWith(fontSize: 12, color: Colors.white),
      showCheckmark: false,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: AppColors.containerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: const TextStyle(
        fontFamily: _heading,
        fontWeight: FontWeight.w700,
        fontSize: 20,
        color: AppColors.ink,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomAppBarTheme: const BottomAppBarTheme(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: Color(0x33C43B70),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.border),
    badgeTheme: const BadgeThemeData(backgroundColor: AppColors.coral),
  );
}
