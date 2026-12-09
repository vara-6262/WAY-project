import 'package:flutter/material.dart';

/// Palette WAY: lime su nero caldo. Unica sorgente dei colori dell'app,
/// agganciata al ThemeData come extension.
@immutable
class WayColors extends ThemeExtension<WayColors> {
  const WayColors({
    required this.canvas,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.lineSoft,
    required this.accent,
    required this.accentInk,
    required this.accentTint,
    required this.accentSoft,
    required this.easy,
    required this.easyTint,
    required this.media,
    required this.mediaTint,
    required this.hard,
    required this.hardTint,
    required this.advice,
  });

  final Color canvas;
  final Color surface;
  final Color surface2;
  final Color surface3;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color line;
  final Color lineSoft;
  final Color accent;
  final Color accentInk;
  final Color accentTint;
  final Color accentSoft;

  /// Difficolta': verde facile, viola media, rosso difficile.
  final Color easy;
  final Color easyTint;
  final Color media;
  final Color mediaTint;
  final Color hard;
  final Color hardTint;

  /// Colore dei suggerimenti e degli occhielli del tutorial.
  final Color advice;

  /// Unico tema: neon del design system (giallo #EFFF00 su nero neutro).
  /// Revisione dei semantici: i 500 del design system (#22C55E, #A855F7,
  /// #EF4444, #3B82F6) sono saturi quanto l'accento e accanto al neon
  /// vibrano; scuri come sono, sul nero si leggono anche peggio. Qui sono
  /// toni piu' chiari e meno saturi: si leggono meglio sul nero e lasciano
  /// il neon unico colore "forte" dell'interfaccia.
  static const dark = WayColors(
    canvas: Color(0xFF0B0B0B),
    surface: Color(0xFF141414),
    surface2: Color(0xFF1A1A1A),
    surface3: Color(0xFF262626),
    ink: Color(0xFFF5F5F5),
    inkSoft: Color(0xFFC8C8CC),
    inkFaint: Color(0xFF8E8E93),
    line: Color(0xFF262626),
    lineSoft: Color(0xFF1C1C1C),
    accent: Color(0xFFEFFF00),
    accentInk: Color(0xFF0B0B0B),
    accentTint: Color(0xFF24260A),
    accentSoft: Color(0xFFA9B22A),
    // Success: menta chiara, non il verde pieno.
    easy: Color(0xFF7DD8A6),
    easyTint: Color(0xFF14241B),
    // Reward: lilla chiaro. E' anche il colore del bonus.
    media: Color(0xFFB59CFF),
    mediaTint: Color(0xFF1F1A30),
    // Alert: corallo, si legge senza urlare.
    hard: Color(0xFFFF7B6E),
    hardTint: Color(0xFF2B1614),
    // Info: azzurro polvere.
    advice: Color(0xFF8AB4FF),
  );

  @override
  WayColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surface2,
    Color? surface3,
    Color? ink,
    Color? inkSoft,
    Color? inkFaint,
    Color? line,
    Color? lineSoft,
    Color? accent,
    Color? accentInk,
    Color? accentTint,
    Color? accentSoft,
    Color? easy,
    Color? easyTint,
    Color? media,
    Color? mediaTint,
    Color? hard,
    Color? hardTint,
    Color? advice,
  }) {
    return WayColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      ink: ink ?? this.ink,
      inkSoft: inkSoft ?? this.inkSoft,
      inkFaint: inkFaint ?? this.inkFaint,
      line: line ?? this.line,
      lineSoft: lineSoft ?? this.lineSoft,
      accent: accent ?? this.accent,
      accentInk: accentInk ?? this.accentInk,
      accentTint: accentTint ?? this.accentTint,
      accentSoft: accentSoft ?? this.accentSoft,
      easy: easy ?? this.easy,
      easyTint: easyTint ?? this.easyTint,
      media: media ?? this.media,
      mediaTint: mediaTint ?? this.mediaTint,
      hard: hard ?? this.hard,
      hardTint: hardTint ?? this.hardTint,
      advice: advice ?? this.advice,
    );
  }

  @override
  WayColors lerp(ThemeExtension<WayColors>? other, double t) {
    if (other is! WayColors) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return WayColors(
      canvas: m(canvas, other.canvas),
      surface: m(surface, other.surface),
      surface2: m(surface2, other.surface2),
      surface3: m(surface3, other.surface3),
      ink: m(ink, other.ink),
      inkSoft: m(inkSoft, other.inkSoft),
      inkFaint: m(inkFaint, other.inkFaint),
      line: m(line, other.line),
      lineSoft: m(lineSoft, other.lineSoft),
      accent: m(accent, other.accent),
      accentInk: m(accentInk, other.accentInk),
      accentTint: m(accentTint, other.accentTint),
      accentSoft: m(accentSoft, other.accentSoft),
      easy: m(easy, other.easy),
      easyTint: m(easyTint, other.easyTint),
      media: m(media, other.media),
      mediaTint: m(mediaTint, other.mediaTint),
      hard: m(hard, other.hard),
      hardTint: m(hardTint, other.hardTint),
      advice: m(advice, other.advice),
    );
  }

}
