import 'package:flutter/material.dart';

import 'way_colors.dart';

/// Due sole famiglie, come nel prototipo: Manrope per tutto il testo,
/// Space Mono per numeri ed etichette. I font sono ASSET LOCALI
/// (assets/fonts, dichiarati in pubspec.yaml): l'app non scarica nulla da
/// server esterni, coerente con "nessun dato trasmesso". Pesi inclusi:
/// Manrope 400-800, Space Mono 400/700 (licenza OFL accanto ai file).
class WayFonts {
  const WayFonts._();

  /// Corpo minimo: sotto gli 11 px il testo non si legge su telefono.
  /// Applicato qui una volta sola, cosi' le chiamate esistenti restano
  /// invariate (9 / 9.5 / 10 diventano 11).
  static const double minSize = 11;

  static TextStyle ui({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double height = 1.45,
    double letterSpacing = 0,
    TextDecoration? decoration = TextDecoration.none,
  }) {
    return TextStyle(
      fontFamily: 'Manrope',
      fontSize: size < minSize ? minSize : size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
    );
  }

  /// Titoli: stesso carattere del testo, pesi alti e tracking negativo.
  static TextStyle display({
    double size = 22,
    FontWeight weight = FontWeight.w800,
    Color? color,
    double height = 1.1,
    double letterSpacing = -0.7,
    TextDecoration decoration = TextDecoration.none,
  }) =>
      ui(
        size: size,
        weight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        decoration: decoration,
      );

  static TextStyle mono({
    double size = 11,
    FontWeight weight = FontWeight.w400,
    Color? color,
    double height = 1.4,
    double letterSpacing = 0.5,
    TextDecoration decoration = TextDecoration.none,
  }) {
    return TextStyle(
      fontFamily: 'SpaceMono',
      fontSize: size < minSize ? minSize : size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      decoration: decoration,
    );
  }

  /// Occhiello maiuscolo delle sezioni.
  static TextStyle label({
    double size = 10,
    Color? color,
    TextDecoration decoration = TextDecoration.none,
  }) =>
      mono(
        size: size,
        weight: FontWeight.w700,
        color: color,
        letterSpacing: 1.2,
        decoration: decoration,
      );
}

class WayTheme {
  const WayTheme._();

  static ThemeData build([WayColors c = WayColors.dark]) {
    final scheme = ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: Brightness.dark,
    ).copyWith(
      surface: c.surface,
      primary: c.accent,
      onPrimary: c.accentInk,
      error: c.hard,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      splashFactory: InkRipple.splashFactory,
      extensions: <ThemeExtension<dynamic>>[c],
      textTheme: TextTheme(
        bodyMedium: WayFonts.ui(color: c.ink),
        bodySmall: WayFonts.ui(size: 12.5, color: c.inkSoft),
        titleMedium: WayFonts.display(size: 16, color: c.ink),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: c.accent,
        inactiveTrackColor: c.surface3,
        thumbColor: c.accent,
        overlayColor: c.accent.withValues(alpha: 0.12),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      ),
    );
  }
}

/// Scorciatoia: `context.c.accent`.
extension WayThemeX on BuildContext {
  WayColors get c => Theme.of(this).extension<WayColors>()!;
}

/// Colore del testo su superficie piena (accento).
extension WayColorsX on WayColors {
  Color get onSolid => accentInk;
}
