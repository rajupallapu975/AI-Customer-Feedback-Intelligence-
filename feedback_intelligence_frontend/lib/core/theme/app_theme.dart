import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

/// Semantic theme extension providing consistent light/dark surface & badge tokens.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.canvas,
    required this.surface,
    required this.surfaceMuted,
    required this.border,
    required this.borderStrong,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.positiveBg,
    required this.positiveFg,
    required this.negativeBg,
    required this.negativeFg,
    required this.neutralBg,
    required this.neutralFg,
    required this.warningBg,
    required this.warningFg,
    required this.primarySoft,
    required this.secondarySoft,
    required this.cardShadow,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceMuted;
  final Color border;
  final Color borderStrong;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color positiveBg;
  final Color positiveFg;
  final Color negativeBg;
  final Color negativeFg;
  final Color neutralBg;
  final Color neutralFg;
  final Color warningBg;
  final Color warningFg;
  final Color primarySoft;
  final Color secondarySoft;
  final Color cardShadow;

  static const AppSemanticColors light = AppSemanticColors(
    canvas: AppColors.lightBackground,
    surface: AppColors.lightSurface,
    surfaceMuted: AppColors.lightSurfaceMuted,
    border: AppColors.lightBorder,
    borderStrong: AppColors.lightBorderStrong,
    textPrimary: AppColors.navy900,
    textSecondary: AppColors.slate600,
    textMuted: AppColors.slate500,
    positiveBg: AppColors.positiveSoft,
    positiveFg: AppColors.positiveText,
    negativeBg: AppColors.negativeSoft,
    negativeFg: AppColors.negativeText,
    neutralBg: AppColors.neutralSoft,
    neutralFg: AppColors.neutralText,
    warningBg: AppColors.warningSoft,
    warningFg: AppColors.warningText,
    primarySoft: AppColors.primarySoft,
    secondarySoft: AppColors.secondarySoft,
    cardShadow: Color(0x0A0F172A),
  );

  static const AppSemanticColors dark = AppSemanticColors(
    canvas: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    surfaceMuted: AppColors.darkSurfaceMuted,
    border: AppColors.darkBorder,
    borderStrong: AppColors.darkBorderStrong,
    textPrimary: AppColors.darkTextPrimary,
    textSecondary: AppColors.darkTextSecondary,
    textMuted: AppColors.darkTextMuted,
    positiveBg: AppColors.positiveSoftDark,
    positiveFg: Color(0xFF6EE7B7),
    negativeBg: AppColors.negativeSoftDark,
    negativeFg: Color(0xFFFCA5A5),
    neutralBg: AppColors.neutralSoftDark,
    neutralFg: Color(0xFFCBD5E1),
    warningBg: AppColors.warningSoftDark,
    warningFg: Color(0xFFFCD34D),
    primarySoft: Color(0xFF251F5E),
    secondarySoft: Color(0xFF172554),
    cardShadow: Color(0x33000000),
  );

  @override
  AppSemanticColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceMuted,
    Color? border,
    Color? borderStrong,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? positiveBg,
    Color? positiveFg,
    Color? negativeBg,
    Color? negativeFg,
    Color? neutralBg,
    Color? neutralFg,
    Color? warningBg,
    Color? warningFg,
    Color? primarySoft,
    Color? secondarySoft,
    Color? cardShadow,
  }) {
    return AppSemanticColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      positiveBg: positiveBg ?? this.positiveBg,
      positiveFg: positiveFg ?? this.positiveFg,
      negativeBg: negativeBg ?? this.negativeBg,
      negativeFg: negativeFg ?? this.negativeFg,
      neutralBg: neutralBg ?? this.neutralBg,
      neutralFg: neutralFg ?? this.neutralFg,
      warningBg: warningBg ?? this.warningBg,
      warningFg: warningFg ?? this.warningFg,
      primarySoft: primarySoft ?? this.primarySoft,
      secondarySoft: secondarySoft ?? this.secondarySoft,
      cardShadow: cardShadow ?? this.cardShadow,
    );
  }

  @override
  AppSemanticColors lerp(covariant ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      positiveBg: Color.lerp(positiveBg, other.positiveBg, t)!,
      positiveFg: Color.lerp(positiveFg, other.positiveFg, t)!,
      negativeBg: Color.lerp(negativeBg, other.negativeBg, t)!,
      negativeFg: Color.lerp(negativeFg, other.negativeFg, t)!,
      neutralBg: Color.lerp(neutralBg, other.neutralBg, t)!,
      neutralFg: Color.lerp(neutralFg, other.neutralFg, t)!,
      warningBg: Color.lerp(warningBg, other.warningBg, t)!,
      warningFg: Color.lerp(warningFg, other.warningFg, t)!,
      primarySoft: Color.lerp(primarySoft, other.primarySoft, t)!,
      secondarySoft: Color.lerp(secondarySoft, other.secondarySoft, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
    );
  }
}

extension ThemeContextExtension on BuildContext {
  AppSemanticColors get semanticColors =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.light;
}

/// Application Material 3 Light and Dark themes using Inter typography.
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _buildTheme(Brightness.light, AppSemanticColors.light);

  static ThemeData dark() => _buildTheme(Brightness.dark, AppSemanticColors.dark);

  static ThemeData _buildTheme(Brightness brightness, AppSemanticColors semantic) {
    final isDark = brightness == Brightness.dark;
    final baseScheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: brightness,
    ).copyWith(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.secondary,
      onSecondary: Colors.white,
      surface: semantic.surface,
      onSurface: semantic.textPrimary,
      outline: semantic.border,
      error: AppColors.negative,
    );

    final baseText = isDark
        ? ThemeData(brightness: Brightness.dark).textTheme
        : ThemeData(brightness: Brightness.light).textTheme;

    final interTheme = GoogleFonts.interTextTheme(baseText).apply(
      bodyColor: semantic.textPrimary,
      displayColor: semantic.textPrimary,
    );

    TextStyle inter({
      required double size,
      FontWeight weight = FontWeight.w400,
      double? letterSpacing,
      double? height,
      Color? color,
    }) {
      return GoogleFonts.inter(
        fontSize: size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        height: height,
        color: color,
      ).copyWith(
        fontFamilyFallback: const ['Segoe UI', 'Roboto', 'sans-serif'],
      );
    }

    final textTheme = interTheme.copyWith(
      headlineMedium: inter(
        size: 24,
        weight: FontWeight.w700,
        letterSpacing: -0.5,
        color: semantic.textPrimary,
      ),
      headlineSmall: inter(
        size: 20,
        weight: FontWeight.w600,
        letterSpacing: -0.3,
        color: semantic.textPrimary,
      ),
      titleLarge: inter(
        size: 17,
        weight: FontWeight.w600,
        letterSpacing: -0.2,
        color: semantic.textPrimary,
      ),
      titleMedium: inter(
        size: 15,
        weight: FontWeight.w600,
        color: semantic.textPrimary,
      ),
      titleSmall: inter(
        size: 13,
        weight: FontWeight.w600,
        color: semantic.textPrimary,
      ),
      bodyLarge: inter(
        size: 15,
        height: 1.5,
        color: semantic.textPrimary,
      ),
      bodyMedium: inter(
        size: 14,
        height: 1.45,
        color: semantic.textSecondary,
      ),
      bodySmall: inter(
        size: 12,
        height: 1.4,
        color: semantic.textMuted,
      ),
      labelLarge: inter(
        size: 14,
        weight: FontWeight.w500,
      ),
      labelMedium: inter(
        size: 12,
        weight: FontWeight.w500,
      ),
      labelSmall: inter(
        size: 11,
        weight: FontWeight.w500,
      ),
    );

    final primaryButtonTextStyle = inter(
      size: 14,
      weight: FontWeight.w500,
      letterSpacing: 0.1,
      height: 1.2,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: baseScheme,
      scaffoldBackgroundColor: semantic.canvas,
      textTheme: textTheme,
      extensions: [semantic],
      dividerTheme: DividerThemeData(
        color: semantic.border,
        thickness: 1,
        space: 1,
      ),
      cardTheme: CardThemeData(
        color: semantic.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          side: BorderSide(color: semantic.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: semantic.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
          side: BorderSide(color: semantic.border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: semantic.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        hintStyle: TextStyle(color: semantic.textMuted, fontSize: 13.5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: semantic.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: semantic.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: const BorderSide(color: AppColors.negative),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: primaryButtonTextStyle,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: primaryButtonTextStyle,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: semantic.textPrimary,
          side: BorderSide(color: semantic.border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: primaryButtonTextStyle,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: inter(
            size: 13,
            weight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: semantic.surfaceMuted,
        selectedColor: semantic.primarySoft,
        side: BorderSide(color: semantic.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        labelStyle: TextStyle(fontSize: 12.5, color: semantic.textSecondary),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.navy900,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
    );
  }
}
