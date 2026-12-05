import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/way_theme.dart';

/// Anello della giornata. Oltre il 100% disegna un secondo arco sopra il
/// primo, cosi' il superamento si vede invece di essere tagliato.
/// L'arco e il numero si animano fino al nuovo valore.
class ProgressRing extends StatelessWidget {
  const ProgressRing(
      {super.key,
      required this.percent,
      this.size = 104,
      this.mark,
      this.markColor});

  final int percent;
  final double size;

  /// "Potenziale": punteggio classico (senza ruggine). Se > percent, disegna una
  /// spunta sull'anello per mostrare quanto si potrebbe ottenere.
  final int? mark;
  final Color? markColor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final noAnim = MediaQuery.of(context).disableAnimations;
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: percent.toDouble()),
        duration: noAnim ? Duration.zero : const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        builder: (ctx, val, _) => Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size(size, size),
              painter: _RingPainter(
                percent: val,
                track: c.surface3,
                base: c.accent,
                overflow: c.easy,
                mark: (mark != null && mark! > percent)
                    ? mark!.toDouble()
                    : null,
                markColor: markColor ?? c.inkSoft,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${val.round()}',
                  style: WayFonts.display(
                    size: 27,
                    color: c.ink,
                    letterSpacing: -1.1,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '% GIORNO',
                  style: WayFonts.mono(
                      size: 9, color: c.inkFaint, letterSpacing: 1.2),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.percent,
    required this.track,
    required this.base,
    required this.overflow,
    this.mark,
    this.markColor,
  });

  final double percent;
  final Color track;
  final Color base;
  final Color overflow;
  final double? mark;
  final Color? markColor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.085;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - stroke) / 2,
    );

    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(rect.center, rect.width / 2, trackPaint);

    const start = -math.pi / 2;
    final basePaint = Paint()
      ..color = base
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    final baseSweep = (percent.clamp(0, 100) / 100) * 2 * math.pi;
    if (baseSweep > 0) canvas.drawArc(rect, start, baseSweep, false, basePaint);

    final extra = (percent - 100).clamp(0, 100);
    if (extra > 0) {
      final overPaint = Paint()
        ..color = overflow
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, start, (extra / 100) * 2 * math.pi, false, overPaint);
    }

    // "Potenziale": l'anello continua, sbiadito, dal punteggio reale fino al
    // classico (senza ruggine). Il pieno = quello che stai prendendo, il
    // fantasma = quello che la ruggine ti sta trattenendo. Niente numeri.
    final m = mark;
    if (m != null && m > percent) {
      final p0 = percent.clamp(0, 100) / 100;
      final p1 = m.clamp(0, 100) / 100;
      final from = start + p0 * 2 * math.pi;
      final sweep = (p1 - p0) * 2 * math.pi;
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          from,
          sweep,
          false,
          Paint()
            ..color = base.withValues(alpha: 0.26)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt,
        );
      }
      // Tacca netta in cima al potenziale: il "traguardo" del giorno.
      final a = start + p1 * 2 * math.pi;
      final ctr = rect.center;
      final outer = rect.width / 2 + stroke / 2;
      final inner = rect.width / 2 - stroke / 2;
      canvas.drawLine(
        Offset(ctr.dx + inner * math.cos(a), ctr.dy + inner * math.sin(a)),
        Offset(ctr.dx + outer * math.cos(a), ctr.dy + outer * math.sin(a)),
        Paint()
          ..color = (markColor ?? base).withValues(alpha: 0.9)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.percent != percent ||
      old.base != base ||
      old.track != track ||
      old.mark != mark;
}
