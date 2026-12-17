import 'package:flutter/material.dart';

/// Talangin editorial palette defined in Blueprint Section 02.
/// Warm neutral paper base with Ink text, Terracotta primary accent,
/// Muted Blue for positive/receiving status, and Dusty Rose for paying/secondary status.
abstract final class AppPalette {
  // Light (Paper) palette — exact hex codes from Blueprint
  static const Color ink = Color(0xFF252525);
  static const Color paper = Color(0xFFF7F5F0);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color line = Color(0xFFE7E3DC);
  static const Color terracotta = Color(0xFFB96F52);
  static const Color terracottaTint = Color(0xFFF4EAE5);
  static const Color mutedBlue = Color(0xFF637C91);
  static const Color mutedBlueTint = Color(0xFFEDF1F4);
  static const Color dustyRose = Color(0xFFB77B78);
  static const Color dustyRoseTint = Color(0xFFF5ECEB);
  static const Color mutedGray = Color(0xFF77766F);
  static const Color mutedGrayTint = Color(0xFFEEECE7);

  // Editorial Dark (Warm Charcoal) palette — optional theme setting
  static const Color darkInk = Color(0xFFF2EFE9);
  static const Color darkPaper = Color(0xFF1B1A18);
  static const Color darkSurface = Color(0xFF242320);
  static const Color darkLine = Color(0xFF35332E);
  static const Color darkTerracotta = Color(0xFFC97D60);
  static const Color darkTerracottaTint = Color(0xFF342620);
  static const Color darkMutedBlue = Color(0xFF7E97AC);
  static const Color darkMutedBlueTint = Color(0xFF212930);
  static const Color darkDustyRose = Color(0xFFC98D8A);
  static const Color darkDustyRoseTint = Color(0xFF332625);
  static const Color darkMutedGray = Color(0xFFA2A098);
  static const Color darkMutedGrayTint = Color(0xFF2D2C28);
}

@immutable
class TalanginColors extends ThemeExtension<TalanginColors> {
  const TalanginColors({
    required this.ink,
    required this.paper,
    required this.surface,
    required this.line,
    required this.terracotta,
    required this.terracottaTint,
    required this.mutedBlue,
    required this.mutedBlueTint,
    required this.dustyRose,
    required this.dustyRoseTint,
    required this.mutedGray,
    required this.mutedGrayTint,
  });

  final Color ink;
  final Color paper;
  final Color surface;
  final Color line;
  final Color terracotta;
  final Color terracottaTint;
  final Color mutedBlue;
  final Color mutedBlueTint;
  final Color dustyRose;
  final Color dustyRoseTint;
  final Color mutedGray;
  final Color mutedGrayTint;

  static const light = TalanginColors(
    ink: AppPalette.ink,
    paper: AppPalette.paper,
    surface: AppPalette.surface,
    line: AppPalette.line,
    terracotta: AppPalette.terracotta,
    terracottaTint: AppPalette.terracottaTint,
    mutedBlue: AppPalette.mutedBlue,
    mutedBlueTint: AppPalette.mutedBlueTint,
    dustyRose: AppPalette.dustyRose,
    dustyRoseTint: AppPalette.dustyRoseTint,
    mutedGray: AppPalette.mutedGray,
    mutedGrayTint: AppPalette.mutedGrayTint,
  );

  static const dark = TalanginColors(
    ink: AppPalette.darkInk,
    paper: AppPalette.darkPaper,
    surface: AppPalette.darkSurface,
    line: AppPalette.darkLine,
    terracotta: AppPalette.darkTerracotta,
    terracottaTint: AppPalette.darkTerracottaTint,
    mutedBlue: AppPalette.darkMutedBlue,
    mutedBlueTint: AppPalette.darkMutedBlueTint,
    dustyRose: AppPalette.darkDustyRose,
    dustyRoseTint: AppPalette.darkDustyRoseTint,
    mutedGray: AppPalette.darkMutedGray,
    mutedGrayTint: AppPalette.darkMutedGrayTint,
  );

  @override
  TalanginColors copyWith({
    Color? ink,
    Color? paper,
    Color? surface,
    Color? line,
    Color? terracotta,
    Color? terracottaTint,
    Color? mutedBlue,
    Color? mutedBlueTint,
    Color? dustyRose,
    Color? dustyRoseTint,
    Color? mutedGray,
    Color? mutedGrayTint,
  }) {
    return TalanginColors(
      ink: ink ?? this.ink,
      paper: paper ?? this.paper,
      surface: surface ?? this.surface,
      line: line ?? this.line,
      terracotta: terracotta ?? this.terracotta,
      terracottaTint: terracottaTint ?? this.terracottaTint,
      mutedBlue: mutedBlue ?? this.mutedBlue,
      mutedBlueTint: mutedBlueTint ?? this.mutedBlueTint,
      dustyRose: dustyRose ?? this.dustyRose,
      dustyRoseTint: dustyRoseTint ?? this.dustyRoseTint,
      mutedGray: mutedGray ?? this.mutedGray,
      mutedGrayTint: mutedGrayTint ?? this.mutedGrayTint,
    );
  }

  @override
  TalanginColors lerp(ThemeExtension<TalanginColors>? other, double t) {
    if (other is! TalanginColors) return this;
    return TalanginColors(
      ink: Color.lerp(ink, other.ink, t)!,
      paper: Color.lerp(paper, other.paper, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      line: Color.lerp(line, other.line, t)!,
      terracotta: Color.lerp(terracotta, other.terracotta, t)!,
      terracottaTint: Color.lerp(terracottaTint, other.terracottaTint, t)!,
      mutedBlue: Color.lerp(mutedBlue, other.mutedBlue, t)!,
      mutedBlueTint: Color.lerp(mutedBlueTint, other.mutedBlueTint, t)!,
      dustyRose: Color.lerp(dustyRose, other.dustyRose, t)!,
      dustyRoseTint: Color.lerp(dustyRoseTint, other.dustyRoseTint, t)!,
      mutedGray: Color.lerp(mutedGray, other.mutedGray, t)!,
      mutedGrayTint: Color.lerp(mutedGrayTint, other.mutedGrayTint, t)!,
    );
  }
}

extension TalanginThemeContext on BuildContext {
  TalanginColors get colors =>
      Theme.of(this).extension<TalanginColors>() ?? TalanginColors.light;

  TextTheme get textTheme => Theme.of(this).textTheme;
}

