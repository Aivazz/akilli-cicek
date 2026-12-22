import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Crisp iOS grouped botanical palette & tonal surface ladder.
class AppColors {
  AppColors._();

  // Neutral iOS grouped canvas & crisp white grouped surfaces
  static const Color canvas = Color(0xFFF2F4F1);
  static const Color well = Color(0xFFE6EBE3);
  static const Color wellPressed = Color(0xFFDCE2D8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color hairline = Color(0x160F1C15); // 0.5px iOS separator

  // Deep obsidian for Hero Stage, Floating Island & Precision telemetry
  static const Color obsidian = Color(0xFF0F1C15);
  static const Color obsidianGlass = Color(0xE20F1C15);
  static const Color obsidianElevated = Color(0xFF1A2D22);

  // Restrained botanical & iOS system signals
  static const Color leafGreen = Color(0xFF1F6E38);
  static const Color leafGreenSoft = Color(0x161F6E38);
  static const Color sproutLime = Color(0xFF8CE052);
  static const Color waterBlue = Color(0xFF007AFF);
  static const Color waterBlueBright = Color(0xFF38BDF8);
  static const Color waterBlueSoft = Color(0x18007AFF);

  static const Color warningAmber = Color(0xFFD98A00);
  static const Color warningSoft = Color(0x1AD98A00);
  static const Color alertRed = Color(0xFFD93829);
  static const Color alertSoft = Color(0x18D93829);

  // Typography hierarchy
  static const Color textPrimary = Color(0xFF0F1C15);
  static const Color textSecondary = Color(0xFF5A685F);
  static const Color textTertiary = Color(0xFF88958C);
  static const Color textOnDark = Color(0xFFF7F8F5);
  static const Color textOnDarkMuted = Color(0xFFA3B4A9);

  // Backwards-compatible aliases
  static const Color sageBg = canvas;
  static const Color border = Color(0xFFE1E5DD);
  static const Color forestDark = obsidian;
  static const Color forestMid = obsidianElevated;
  static const Color warningYellow = Color(0xFFF2C94C);
}

class AppShadows {
  AppShadows._();

  // Ultra-subtle ambient lift; surfaces separate mainly by tonal contrast.
  static const List<BoxShadow> surface = [
    BoxShadow(
      color: Color(0x08111E17),
      blurRadius: 10,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> island = [
    BoxShadow(
      color: Color(0x360B140F),
      blurRadius: 26,
      offset: Offset(0, 12),
    ),
    BoxShadow(
      color: Color(0x160B140F),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> pillThumb = [
    BoxShadow(
      color: Color(0x18111E17),
      blurRadius: 6,
      offset: Offset(0, 2),
    ),
  ];
}

class BouncingScrollBehavior extends MaterialScrollBehavior {
  const BouncingScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
    );
  }
}

class AppTheme {
  AppTheme._();

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.leafGreen,
        primary: AppColors.leafGreen,
        secondary: AppColors.waterBlue,
        surface: AppColors.surface,
        error: AppColors.alertRed,
      ),
      scaffoldBackgroundColor: AppColors.canvas,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
    );

    return base.copyWith(
      cupertinoOverrideTheme: const CupertinoThemeData(
        primaryColor: AppColors.leafGreen,
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.canvas,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dividerColor: AppColors.hairline,
      dividerTheme: const DividerThemeData(
        color: AppColors.hairline,
        thickness: 0.6,
        space: 1,
      ),
      textTheme: base.textTheme.copyWith(
        displaySmall: const TextStyle(
          fontSize: 44,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -1.6,
          height: 1.0,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        headlineMedium: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -0.7,
          height: 1.12,
        ),
        titleLarge: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          letterSpacing: -0.4,
        ),
        titleMedium: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
          letterSpacing: -0.2,
        ),
        bodyMedium: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w400,
          color: AppColors.textPrimary,
          height: 1.4,
        ),
        bodySmall: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w400,
          color: AppColors.textSecondary,
          height: 1.35,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.leafGreen,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 15.5,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          backgroundColor: AppColors.well,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14.5,
            letterSpacing: -0.2,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.well,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.leafGreen, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.obsidian,
        contentTextStyle: const TextStyle(
          color: AppColors.textOnDark,
          fontSize: 13.5,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
