import 'package:flutter/material.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../theme/way_theme.dart';

/// Un giorno CON dato nel grafico scorrevole. I giorni senza dato non ci
/// sono proprio: [cutBefore] dice quanti ne sono stati tolti subito prima di
/// questo punto, e il grafico lo segna con un taglio verticale.
class DayPoint {
  const DayPoint(this.day, this.value, {this.color, this.cutBefore = 0});
  final DateTime day;
  final double value;
  final Color? color;
  final int cutBefore;
}

/// Costruisce i punti da [first] a [last]: tiene solo i giorni per cui
/// [value] da' un numero, e conta come taglio i giorni [expected] rimasti
/// senza dato (quelli non previsti, es. fuori dai giorni della task, non
/// sono un buco e non generano taglio). [last] (oggi) entra solo se ha dato.
List<DayPoint> buildDayPoints({
  required DateTime first,
  required DateTime last,
  required double? Function(DateTime) value,
  bool Function(DateTime)? expected,
  Color? Function(DateTime, double)? color,
  int maxDays = 400,
}) {
  var d = Dates.dayOf(first);
  final end = Dates.dayOf(last);
  final floor = Dates.addDays(end, -maxDays);
  if (d.isBefore(floor)) d = floor;
  final out = <DayPoint>[];
  var cut = 0;
  while (!d.isAfter(end)) {
    final v = value(d);
    if (v != null) {
      out.add(DayPoint(d, v,
          color: color?.call(d, v), cutBefore: out.isEmpty ? 0 : cut));
      cut = 0;
    } else if (expected == null || expected(d)) {
      cut++;
    }
    d = Dates.addDays(d, 1);
  }
  return out;
}

/// Grafico a linea con FINESTRA FISSA di [window] giorni con dato (un punto =
/// un giorno, mai medie), scorrevole in orizzontale verso il passato. Parte
/// allineato a destra sull'ultimo giorno. I giorni senza dato sono esclusi e
/// segnati da un taglio tratteggiato con quanti giorni mancano.
///
/// Gesti: trascina in orizzontale per scorrere; tocca un punto per leggerne
/// il valore.
class ScrollDayChart extends StatefulWidget {
  const ScrollDayChart({
    super.key,
    required this.points,
    this.window = 14,
    this.height = 140,
    this.guide,
    this.guideLabel,
    this.format,
    this.color,
    this.onWindowChanged,
    this.emptyLabel,
    this.fixedScale = false,
  });

  final List<DayPoint> points;
  final int window;
  final double height;
  final double? guide;
  final String? guideLabel;
  final String Function(double v)? format;
  final Color? color;

  /// Indici [start, end] (inclusi) dei punti visibili, per riassunti esterni.
  final void Function(int start, int end)? onWindowChanged;
  final String? emptyLabel;

  /// Scala Y da 0 al massimo di TUTTO lo storico, uguale mentre scorri:
  /// serve a confrontare periodi lontani (crescita nel lungo termine).
  final bool fixedScale;

  @override
  State<ScrollDayChart> createState() => _ScrollDayChartState();
}

class _ScrollDayChartState extends State<ScrollDayChart> {
  /// Scorrimento in punti dal bordo destro (0 = ultimo giorno a destra).
  double _offset = 0;
  int? _sel;
  int _lastStart = -1, _lastEnd = -1;

  int get _n => widget.points.length;
  double get _maxOffset =>
      (_n - widget.window).clamp(0, 1 << 30).toDouble();

  @override
  void didUpdateWidget(ScrollDayChart old) {
    super.didUpdateWidget(old);
    if (old.points.length != widget.points.length) {
      _offset = _offset.clamp(0, _maxOffset);
      _sel = null;
    }
  }

  (int, int) _visible() {
    if (_n == 0) return (0, -1);
    final end = (_n - 1 - _offset.floor()).clamp(0, _n - 1);
    final start = (end - widget.window + 1).clamp(0, _n - 1);
    return (start, end);
  }

  void _notify() {
    final cb = widget.onWindowChanged;
    if (cb == null) return;
    final (s, e) = _visible();
    if (s == _lastStart && e == _lastEnd) return;
    _lastStart = s;
    _lastEnd = e;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cb(s, e);
    });
  }

  void jumpToLatest() => setState(() {
        _offset = 0;
        _sel = null;
      });

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final line = widget.color ?? c.accent;
    final fmt = widget.format ??
        ((v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1));
    _notify();
    final (vs, ve) = _visible();
    final months = context.s.months;
    String rangeText() {
      if (_n == 0) return '';
      final a = widget.points[vs].day, b = widget.points[ve].day;
      String f(DateTime d) =>
          '${d.day} ${months[d.month - 1].substring(0, 3).toLowerCase()}';
      return a == b ? f(a) : '${f(a)} – ${f(b)}';
    }

    final atLatest = _offset < 0.5;
    const labelH = 18.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Intervallo visibile + ritorno a oggi: sostituiscono i pulsanti del
        // periodo. A sinistra un indizio che si puo' scorrere indietro.
        SizedBox(
          height: 22,
          child: Row(children: [
            if (_maxOffset > 0)
              Icon(Icons.chevron_left_rounded,
                  size: 16,
                  color: _offset < _maxOffset - 0.5
                      ? c.inkSoft
                      : c.inkFaint.withValues(alpha: 0.3)),
            Expanded(
              child: Text(rangeText(),
                  style: WayFonts.mono(size: 10, color: c.inkSoft)),
            ),
            if (!atLatest)
              GestureDetector(
                onTap: jumpToLatest,
                child: Row(children: [
                  Text(context.s.backToToday,
                      style: WayFonts.ui(
                          size: 11.5,
                          weight: FontWeight.w700,
                          color: c.accent)),
                  Icon(Icons.chevron_right_rounded, size: 16, color: c.accent),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: widget.height + labelH,
          child: _n == 0
              ? Center(
                  child: Text(widget.emptyLabel ?? '',
                      style: WayFonts.mono(size: 10, color: c.inkFaint)))
              : LayoutBuilder(builder: (context, cons) {
                  final w = cons.maxWidth;
                  final step = (w - 8) / (widget.window - 1);
                  int nearest(double x) {
                    // x = w - 4 - (n-1-i-offset)*step
                    final i = (_n - 1 - _offset - (w - 4 - x) / step).round();
                    return i.clamp(vs, ve);
                  }

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: _maxOffset <= 0
                        ? null
                        : (d) => setState(() {
                              _sel = null;
                              _offset = (_offset + d.delta.dx / step)
                                  .clamp(0.0, _maxOffset);
                            }),
                    onHorizontalDragEnd: _maxOffset <= 0
                        ? null
                        : (d) => setState(() {
                              // Inerzia minima: un colpo deciso scorre di
                              // qualche giorno in piu', poi aggancia al giorno.
                              final v = d.primaryVelocity ?? 0;
                              _offset = (_offset + v / 900)
                                  .roundToDouble()
                                  .clamp(0.0, _maxOffset);
                            }),
                    onTapDown: (d) {
                      final i = nearest(d.localPosition.dx);
                      setState(() => _sel = _sel == i ? null : i);
                    },
                    child: ClipRect(
                      child: CustomPaint(
                        size: Size(w, widget.height + labelH),
                        painter: _DayChartPainter(
                          points: widget.points,
                          offset: _offset,
                          step: step,
                          vis: (vs, ve),
                          chartH: widget.height,
                          guide: widget.guide,
                          guideLabel: widget.guideLabel,
                          sel: _sel,
                          fixedScale: widget.fixedScale,
                          fmt: fmt,
                          cutLabel: context.s.daysCut,
                          line: line,
                          grid: c.line,
                          surface: c.surface,
                          ink: c.ink,
                          faint: c.inkFaint,
                        ),
                      ),
                    ),
                  );
                }),
        ),
      ],
    );
  }
}

class _DayChartPainter extends CustomPainter {
  _DayChartPainter({
    required this.points,
    required this.offset,
    required this.step,
    required this.vis,
    required this.chartH,
    required this.guide,
    required this.guideLabel,
    required this.sel,
    required this.fixedScale,
    required this.fmt,
    required this.cutLabel,
    required this.line,
    required this.grid,
    required this.surface,
    required this.ink,
    required this.faint,
  });

  final List<DayPoint> points;
  final double offset, step, chartH;
  final (int, int) vis;
  final double? guide;
  final String? guideLabel;
  final int? sel;
  final bool fixedScale;
  final String Function(double) fmt;
  final String Function(int) cutLabel;
  final Color line, grid, surface, ink, faint;

  @override
  void paint(Canvas canvas, Size size) {
    final n = points.length;
    const padTop = 12.0, padBottom = 4.0, padX = 4.0;
    final h = chartH - padTop - padBottom;
    double xAt(int i) => size.width - padX - (n - 1 - i - offset) * step;

    // Scala Y sui punti visibili (piu' uno di margine per lato, cosi' lo
    // scorrimento non fa saltare la scala), guida sempre inclusa.
    final (vs, ve) = vis;
    var lo = double.infinity, hi = -double.infinity;
    final from = fixedScale ? 0 : (vs - 1).clamp(0, n - 1);
    final to = fixedScale ? n - 1 : (ve + 1).clamp(0, n - 1);
    if (fixedScale) lo = 0;
    for (var i = from; i <= to; i++) {
      final v = points[i].value;
      if (v < lo) lo = v;
      if (v > hi) hi = v;
    }
    final g = guide;
    if (g != null) {
      if (g < lo) lo = g;
      if (g > hi) hi = g;
    }
    double yMin, yMax;
    if ((hi - lo).abs() < 1e-9) {
      yMin = lo - 1;
      yMax = hi + 1;
    } else if (fixedScale) {
      yMin = 0;
      yMax = hi * 1.12;
    } else {
      final m = (hi - lo) * 0.15;
      yMin = lo - m;
      yMax = hi + m;
    }
    double yAt(double v) => padTop + h - ((v - yMin) / (yMax - yMin)) * h;

    // Inizio settimana: filo verticale leggerissimo (orientamento).
    final weekPaint = Paint()
      ..color = grid.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (var i = 0; i < n; i++) {
      if (points[i].day.weekday == DateTime.monday && points[i].cutBefore == 0) {
        final x = xAt(i) - step / 2;
        canvas.drawLine(Offset(x, padTop), Offset(x, padTop + h), weekPaint);
      }
    }

    if (g != null) {
      final gy = yAt(g);
      final gp = Paint()
        ..color = grid
        ..strokeWidth = 1;
      var gx = 0.0;
      while (gx < size.width) {
        canvas.drawLine(Offset(gx, gy), Offset(gx + 3, gy), gp);
        gx += 6;
      }
      if (guideLabel != null) {
        final tp = _tp(guideLabel!, faint, 8.5, FontWeight.w700);
        final lx = size.width - tp.width;
        final ly = (gy - tp.height - 2).clamp(0.0, chartH - tp.height);
        canvas.drawRect(
            Rect.fromLTWH(lx - 3, ly - 1, tp.width + 4, tp.height + 2),
            Paint()..color = surface);
        tp.paint(canvas, Offset(lx, ly));
      }
    }

    // Segmenti continui: si spezzano solo ai tagli (giorni esclusi).
    final segs = <List<int>>[];
    for (var i = 0; i < n; i++) {
      if (i == 0 || points[i].cutBefore > 0) segs.add(<int>[]);
      segs.last.add(i);
    }

    Color colorAt(int i) => points[i].color ?? line;
    for (final s in segs) {
      final pts = [for (final i in s) Offset(xAt(i), yAt(points[i].value))];
      final rect = Rect.fromLTRB(
          pts.first.dx, 0, pts.last.dx + (s.length == 1 ? 1 : 0), size.height);
      Shader? shader(double a) => s.length < 2
          ? null
          : LinearGradient(
              colors: [for (final i in s) colorAt(i).withValues(alpha: a)],
              stops: [
                for (var k = 0; k < s.length; k++) k / (s.length - 1)
              ],
            ).createShader(rect);
      final path = Path();
      _smooth(path, pts);
      final fill = Path()
        ..addPath(path, Offset.zero)
        ..lineTo(pts.last.dx, padTop + h)
        ..lineTo(pts.first.dx, padTop + h)
        ..close();
      canvas.drawPath(
          fill,
          Paint()
            ..shader = shader(0.12)
            ..color = line.withValues(alpha: 0.12));
      canvas.drawPath(
          path,
          Paint()
            ..shader = shader(1)
            ..color = line
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      for (var k = 0; k < s.length; k++) {
        canvas.drawCircle(pts[k], 2.2, Paint()..color = colorAt(s[k]));
      }
    }

    // Tagli: barra tratteggiata a meta' tra i due giorni + giorni esclusi.
    final cutPaint = Paint()
      ..color = faint.withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    for (var i = 1; i < n; i++) {
      final cut = points[i].cutBefore;
      if (cut <= 0) continue;
      final x = (xAt(i - 1) + xAt(i)) / 2;
      var y = padTop + 10;
      while (y < padTop + h) {
        canvas.drawLine(Offset(x, y), Offset(x, (y + 3).clamp(0, padTop + h)),
            cutPaint);
        y += 6;
      }
      final tp = _tp(cutLabel(cut), faint, 8, FontWeight.w700);
      canvas.drawRect(
          Rect.fromLTWH(x - tp.width / 2 - 2, padTop - 2, tp.width + 4,
              tp.height + 2),
          Paint()..color = surface);
      tp.paint(canvas, Offset(x - tp.width / 2, padTop - 1));
    }

    // Etichette dei giorni, una per punto (meta' se troppo fitte).
    final every = step < 15 ? 2 : 1;
    for (var i = 0; i < n; i++) {
      if ((n - 1 - i) % every != 0) continue;
      final x = xAt(i);
      if (x < -10 || x > size.width + 10) continue;
      final d = points[i].day;
      final tp = _tp('${d.day}', faint, 8.5, FontWeight.w500);
      tp.paint(canvas, Offset(x - tp.width / 2, chartH + 4));
    }

    final i = sel;
    if (i != null && i >= 0 && i < n) {
      final px = xAt(i);
      final py = yAt(points[i].value);
      canvas.drawLine(Offset(px, padTop), Offset(px, padTop + h),
          Paint()
            ..color = faint
            ..strokeWidth = 1);
      canvas.drawCircle(Offset(px, py), 4, Paint()..color = surface);
      canvas.drawCircle(
          Offset(px, py),
          4,
          Paint()
            ..color = colorAt(i)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      final d = points[i].day;
      final tp = _tp('${d.day}/${d.month} · ${fmt(points[i].value)}', surface,
          11, FontWeight.w700);
      final bw = tp.width + 12, bh = tp.height + 8;
      final bx = (px - bw / 2).clamp(0.0, size.width - bw).toDouble();
      final by = (py - bh - 8).clamp(0.0, chartH - bh).toDouble();
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(bx, by, bw, bh), const Radius.circular(6)),
          Paint()..color = ink);
      tp.paint(canvas, Offset(bx + 6, by + 4));
    }
  }

  TextPainter _tp(String s, Color col, double size, FontWeight w) =>
      TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: 'SpaceMono',
                color: col,
                fontSize: size,
                fontWeight: w)),
        textDirection: TextDirection.ltr,
      )..layout();

  void _smooth(Path path, List<Offset> pts) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      path.addOval(Rect.fromCircle(center: pts.first, radius: 0.1));
      return;
    }
    path.moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = i == 0 ? pts[0] : pts[i - 1];
      final p1 = pts[i];
      final p2 = pts[i + 1];
      final p3 = i + 2 < pts.length ? pts[i + 2] : p2;
      final c1 =
          Offset(p1.dx + (p2.dx - p0.dx) / 6, p1.dy + (p2.dy - p0.dy) / 6);
      final c2 =
          Offset(p2.dx - (p3.dx - p1.dx) / 6, p2.dy - (p3.dy - p1.dy) / 6);
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
  }

  @override
  bool shouldRepaint(_DayChartPainter old) =>
      old.points != points ||
      old.offset != offset ||
      old.sel != sel ||
      old.step != step ||
      old.vis != vis;
}
