import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Typography scale using Manrope for headings and Inter for body/figures.
abstract final class AppTypography {
  static const String headingFamily = 'Manrope';
  static const String bodyFamily = 'Inter';

  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static TextTheme buildTextTheme(TalanginColors c) {
    return TextTheme(
      displayLarge: TextStyle(
        fontFamily: headingFamily,
        fontSize: 34,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        height: 1.12,
        color: c.ink,
      ),
      displaySmall: TextStyle(
        fontFamily: headingFamily,
        fontSize: 28,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.6,
        height: 1.18,
        color: c.ink,
      ),
      headlineMedium: TextStyle(
        fontFamily: headingFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        height: 1.24,
        color: c.ink,
      ),
      headlineSmall: TextStyle(
        fontFamily: headingFamily,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.25,
        height: 1.28,
        color: c.ink,
      ),
      titleLarge: TextStyle(
        fontFamily: headingFamily,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.3,
        color: c.ink,
      ),
      titleMedium: TextStyle(
        fontFamily: headingFamily,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
        height: 1.32,
        color: c.ink,
      ),
      titleSmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.1,
        height: 1.35,
        color: c.ink,
      ),
      bodyLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.48,
        color: c.ink,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.45,
        color: c.ink,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.4,
        color: c.mutedGray,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.05,
        height: 1.2,
        color: c.ink,
      ),
      labelMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.2,
        height: 1.2,
        color: c.mutedGray,
      ),
      labelSmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.35,
        height: 1.2,
        color: c.mutedGray,
      ),
    );
  }

  static TextStyle figure(
    BuildContext context, {
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w600,
    Color? color,
  }) {
    final c = context.colors;
    return TextStyle(
      fontFamily: bodyFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontFeatures: tabularFigures,
      letterSpacing: -0.2,
      color: color ?? c.ink,
    );
  }

  static TextStyle heroFigure(
    BuildContext context, {
    double fontSize = 28,
    Color? color,
  }) {
    final c = context.colors;
    return TextStyle(
      fontFamily: headingFamily,
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      fontFeatures: tabularFigures,
      letterSpacing: -0.7,
      height: 1.15,
      color: color ?? c.ink,
    );
  }
}

