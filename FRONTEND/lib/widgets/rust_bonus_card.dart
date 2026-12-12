import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import 'rust_dot.dart';

/// Tasto "i" rotondo: apre un foglio con titolo e testo. Sostituisce le
/// spiegazioni fisse nelle card.
class InfoButton extends StatelessWidget {
  const InfoButton({super.key, required this.title, required this.body, this.extra});

  final String title;
  final String body;

  /// Contenuto grafico opzionale sotto il testo (es. una legenda).
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: '${context.s.info}: $title',
      excludeSemantics: true,
      onTap: () => _open(context),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _open(context),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: Icon(Icons.info_outline_rounded, size: 18, color: c.inkFaint),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) {
    showAppSheet<void>(context, builder: (ctx) {
      final c = ctx.c;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetTitle(title),
          const SizedBox(height: 10),
          Text(body,
              style: WayFonts.ui(size: 13.5, color: c.inkSoft, height: 1.45)),
          if (extra != null) ...[const SizedBox(height: 16), extra!],
        ],
      );
    });
  }
}

/// Bonus effettivo a cui il grafico e' tutto lilla. Prima la scala era la
/// quota del punteggio dal bonus con il pieno al 40%: col tetto al 60%
/// (quota massima ~37%) e la ruggine che ne mette in pausa una parte, i
/// giorni reali restavano quasi sempre neon. Ora il colore segue il bonus
/// effettivo del giorno e arriva al lilla a +30% (il ginocchio della curva).
const double kBonusColorFull = 0.3;

/// Colore di un punto del grafico in base al bonus effettivo del giorno
/// (frazione): neon (nessun bonus) -> lilla (+30% o piu').
Color bonusColor(WayColors c, double bonus) =>
    Color.lerp(c.accent, c.media, (bonus / kBonusColorFull).clamp(0.0, 1.0))!;

/// Legenda dei colori del grafico (dentro il foglio info).
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    Widget row(double bonus, String label) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(
              width: 26,
              height: 6,
              decoration: BoxDecoration(
                color: bonusColor(c, bonus),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Text(label, style: WayFonts.ui(size: 13, color: c.ink)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        height: 8,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          gradient: LinearGradient(colors: [
            bonusColor(c, 0),
            bonusColor(c, kBonusColorFull / 2),
            bonusColor(c, kBonusColorFull),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      row(0, s.legendHabits),
      row(kBonusColorFull / 2, s.legendHalf),
      row(kBonusColorFull, s.legendBonus),
    ]);
  }
}

/// Pillola "+x%" accanto all'anello: il bonus attivo di oggi. Un pallino
/// corallo segnala che una parte e' in pausa per la ruggine.
class BonusPill extends ConsumerWidget {
  const BonusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final active = (data.dayBonusEffective(today) * 100).round();
    final paused = (data.dayBonusPaused(today) * 100).round();
    final on = active > 0;
    return Semantics(
      label: context.s.bonusState(active, paused),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
        decoration: BoxDecoration(
          color: on ? c.mediaTint : c.surface3,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.bolt, size: 14, color: on ? c.media : c.inkFaint),
          const SizedBox(width: 3),
          Text('+$active%',
              style: WayFonts.mono(
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: on ? c.media : c.inkFaint)),
          if (paused >= 1) ...[
            const SizedBox(width: 6),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: c.hard, shape: BoxShape.circle),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Card unica bonus + ruggine (in Andamento): quanto bonus e' attivo, quanto
/// e' in pausa (barra), e TUTTE le task arrugginite, espandibili. Le
/// spiegazioni stanno dietro il tasto info.
class RustBonusCard extends ConsumerStatefulWidget {
  const RustBonusCard({super.key});

  @override
  ConsumerState<RustBonusCard> createState() => _RustBonusCardState();
}

class _RustBonusCardState extends ConsumerState<RustBonusCard> {
  static const _collapsed = 3;
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final active = data.dayBonusEffective(today);
    final paused = data.dayBonusPaused(today);
    final activePct = (active * 100).round();
    final pausedPct = (paused * 100).round();
    final rusty = data.rustyInScope();
    final shown = _expanded ? rusty : rusty.take(_collapsed).toList();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: activePct > 0 ? c.mediaTint : c.surface3,
                shape: BoxShape.circle),
            child: Icon(Icons.bolt,
                size: 19, color: activePct > 0 ? c.media : c.inkFaint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              label: s.bonusState(activePct, pausedPct),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text('+$activePct%',
                          style: WayFonts.display(
                              size: 22,
                              color: activePct > 0 ? c.media : c.inkFaint)),
                      if (pausedPct >= 1) ...[
                        const SizedBox(width: 8),
                        Text('+$pausedPct%',
                            style: WayFonts.mono(size: 12, color: c.hard)
                                .copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: c.hard)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  _BonusBar(active: active, paused: paused),
                ],
              ),
            ),
          ),
          InfoButton(title: s.bonusRustTitle, body: s.bonusRustInfo),
        ]),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: Divider(height: 1, color: c.line),
        ),
        const SizedBox(height: 6),
        if (rusty.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Icon(Icons.eco_outlined, size: 15, color: c.easy),
              const SizedBox(width: 8),
              Text(s.envHealthy,
                  style: WayFonts.mono(
                      size: 10.5, weight: FontWeight.w600, color: c.inkFaint)),
            ]),
          )
        else ...[
          for (final t in shown) _RustyRow(task: t),
          if (rusty.length > _collapsed)
            Semantics(
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _expanded = !_expanded),
                child: SizedBox(
                  height: 40,
                  child: Row(children: [
                    Text(_expanded ? s.showLess : s.showAllN(rusty.length),
                        style: WayFonts.mono(
                            size: 10.5,
                            weight: FontWeight.w700,
                            color: c.inkSoft)),
                    const SizedBox(width: 4),
                    Icon(
                        _expanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 18,
                        color: c.inkSoft),
                  ]),
                ),
              ),
            ),
        ],
      ]),
    );
  }
}

/// Barra del bonus sul suo tetto (60%): lilla = attivo, corallo = in pausa.
class _BonusBar extends StatelessWidget {
  const _BonusBar({required this.active, required this.paused});
  final double active, paused;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    const cap = SabusScoring.bonusCap;
    final a = (active / cap).clamp(0.0, 1.0);
    final p = (paused / cap).clamp(0.0, 1.0 - a);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          return Stack(children: [
            Positioned.fill(child: ColoredBox(color: c.surface3)),
            if (p > 0)
              Positioned(
                left: w * a,
                top: 0,
                bottom: 0,
                width: w * p,
                child: ColoredBox(color: c.hard.withValues(alpha: 0.55)),
              ),
            if (a > 0)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: w * a,
                child: ColoredBox(color: c.media),
              ),
          ]);
        }),
      ),
    );
  }
}

/// Riga di una task arrugginita: pallino, nome, barra salute, completamenti
/// di fila che mancano. Tocco = dettagli della task.
class _RustyRow extends ConsumerWidget {
  const _RustyRow({required this.task});
  final Task task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final rust = data.derivedRust(task).clamp(0.0, 1.0);
    final health = ((1 - rust) * 100).round();
    final left = data.rustRepairsLeft(task);
    final col = RustDot.colorFor(context, rust);
    return Semantics(
      button: true,
      label: context.s.rustyRowLabel(task.name, health, left),
      excludeSemantics: true,
      onTap: () => showTaskDetailSheet(context, ref, task),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showTaskDetailSheet(context, ref, task),
        child: SizedBox(
          height: 40,
          child: Row(children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: col, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WayFonts.ui(
                      size: 13, weight: FontWeight.w600, color: c.ink)),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: 1 - rust,
                  minHeight: 5,
                  backgroundColor: c.surface3,
                  valueColor: AlwaysStoppedAnimation(col),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.replay_rounded, size: 13, color: c.inkFaint),
            const SizedBox(width: 2),
            SizedBox(
              width: 22,
              child: Text('$left',
                  style: WayFonts.mono(
                      size: 11, weight: FontWeight.w700, color: c.inkSoft)),
            ),
            Icon(Icons.chevron_right_rounded, size: 18, color: c.inkFaint),
            const SizedBox(width: 4),
          ]),
        ),
      ),
    );
  }
}
