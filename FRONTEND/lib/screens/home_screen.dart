
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/sabus_scoring.dart';
import 'account_screen.dart';
import 'review_screen.dart';
import 'task_editor_screen.dart';
import '../data/chart_agg.dart';
import 'pack_upgrade_screen.dart';
import '../fx/anchors.dart';
import '../fx/fx_controller.dart';
import '../fx/reward.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/progress_ring.dart';
import '../widgets/line_chart.dart';
import '../widgets/rust_dot.dart';

/// Home: dove si esegue. Le task non si creano qui, si registrano.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.onOpenPlaces});

  final VoidCallback onOpenPlaces;

  /// Un solo punto di scrittura per l'esecuzione: calcola il prima e il
  /// dopo, aggiorna, e decide quanto festeggiare.
  Widget _taskCard(BuildContext context, WidgetRef ref, AppData data,
      Task task, DateTime today) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _lockedWrap(
        // L'uscita dalla finestra blocca solo il check-in, non review/upgrade.
        !data.evolvePending(task) && !data.inWindowNow(task),
        switch (task.kind) {
          TaskKind.maintenance => _MaintenanceRow(task: task, day: today),
          TaskKind.abstinence => _AbstinenceRow(task: task, day: today),
          _ => _ExecutionRow(
              key: ValueKey(task.id),
              task: task,
              day: today,
              onCommit: (v) => _commit(ref, task, v),
            ),
        },
      ),
    );
  }

  void _commit(WidgetRef ref, Task task, double value) {
    final data = ref.read(appProvider);
    final fx = ref.read(fxProvider);
    final today = Dates.today();

    final beforeTask = data.percentOf(task, today);
    final beforeDay = data.dayPercentSabus(today) ?? 0;

    ref.read(appProvider.notifier).setValue(task, value, day: today);

    final after = ref.read(appProvider);
    final afterTask = after.percentOf(task, today);
    final afterDay = after.dayPercentSabus(today) ?? 0;

    final taskWon = beforeTask < 100 && afterTask >= 100;
    final dayWon = beforeDay < 100 && afterDay >= 100;
    if (taskWon && !dayWon) {
      Reward.taskDone(S(ref.read(localeProvider)), fx, task, anchorOf(taskAnchorKey(task.id)));
    }

    if (dayWon) {
      final list = after.tasksFor(today);
      final place = after.activePlace;
      Reward.dayDone(
        S(ref.read(localeProvider)),
        fx,
        origin: anchorOf(ringKey),
        percent: afterDay,
        done: list.where((t) => after.percentOf(t, today) >= 100).length,
        total: list.length,
        streak: after.dayWinStreak(),
        placeName: place?.name ?? 'Core Session',
      );
    }
  }

  /// Vista "tutte": invece di un flat mix di stati, raggruppa le task per
  /// stato (disponibili / in attesa / mantenimento / completate / fallite) con la stessa card. Mostra solo i gruppi non vuoti.
  List<Widget> _groupedAll(BuildContext context, WidgetRef ref, AppData data,
      List<Task> tasks, DateTime today) {
    final avail = <Task>[],
        waiting = <Task>[],
        maint = <Task>[],
        doneL = <Task>[],
        failed = <Task>[];
    for (final t in tasks) {
      // tasksForFilter parte da tasksFor(today): sono tutte previste oggi.
      if (data.percentOf(t, today) >= 100) {
        doneL.add(t);
      } else if (data.windowPassedToday(t)) {
        failed.add(t);
      } else if (t.kind == TaskKind.maintenance ||
          t.kind == TaskKind.abstinence) {
        maint.add(t);
      } else if (!data.inWindowNow(t)) {
        // Non disponibile ADESSO: fuori dalla fascia oraria (es. Pranzo 12-14)
        // o codipendente col trigger non ancora fatto. Stesso criterio del tab
        // "Disponibili", cosi' i due gruppi restano coerenti.
        waiting.add(t);
      } else {
        avail.add(t);
      }
    }
    final s = context.s;
    final out = <Widget>[];
    void section(String label, List<Task> list) {
      if (list.isEmpty) return;
      if (out.isNotEmpty) out.add(const SizedBox(height: 18));
      out.add(SectionLabel(label));
      out.add(const SizedBox(height: 8));
      for (final t in list) {
        out.add(_taskCard(context, ref, data, t, today));
      }
    }

    section(s.filterAvailable, avail);
    section(s.groupWaiting, waiting);
    section(s.maintenance, maint);
    section(s.groupDone, doneL);
    section(s.groupFailed, failed);
    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(clockProvider); // ridisegna al passare dei minuti
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final filter = ref.watch(homeFilterProvider);
    final tasks = [...data.tasksForFilter(filter)]
      ..sort((a, b) {
        // 1) raggruppa per tipo; 2) dentro il gruppo, le piu' vicine all'upgrade
        final k = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
        if (k != 0) return k;
        return data.upgradeRemaining(a).compareTo(data.upgradeRemaining(b));
      });
    final scheduled = data.tasksFor(today);
    final hiddenCount = data.hiddenDay == Dates.key(today)
        ? scheduled.where((t) => data.hidden.contains(t.id)).length
        : 0;
    final score = data.dayPercentSabus(today) ?? 0; // allineato al Sabus (come i grafici e il Trend)
    final done =
        scheduled.where((t) => data.percentOf(t, today) >= 100).length;
    final place = data.activePlace;
    final hour = DateTime.now().hour;
    final greeting = context.s.greeting(hour);
    // Nome profilo (stessa chiave di account_screen). Vuoto -> saluto generico.
    final name =
        ref.read(prefsProvider).getString('way.profile.name')?.trim() ?? '';

    return RefreshIndicator(
      onRefresh: () async => ref.read(appProvider.notifier).refresh(),
      child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.isEmpty ? greeting : '$greeting,',
                    style: WayFonts.display(size: 24, color: c.ink),
                  ),
                  if (name.isNotEmpty)
                    Text(
                      name,
                      style: WayFonts.display(size: 24, color: c.accent),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    context.s.whatToStart,
                    style: WayFonts.ui(size: 12.5, color: c.inkFaint),
                  ),
                ],
              ),
            ),
            Semantics(
              button: true,
              label: context.s.refreshToday,
              excludeSemantics: true,
              onTap: () => ref.read(appProvider.notifier).refresh(),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  ref.read(appProvider.notifier).refresh();
                  showToast(context, context.s.todayRefreshed);
                },
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.refresh_rounded,
                      size: 22, color: c.inkSoft),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Semantics(
              button: true,
              label: context.s.account,
              excludeSemantics: true,
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountScreen())),
              child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountScreen())),
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.surface2,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.line),
                ),
                // Iniziale del profilo; senza nome un'icona neutra
                // (prima era una 'M' fissa per tutti).
                child: name.isEmpty
                    ? Icon(Icons.person_outline, size: 20, color: c.inkSoft)
                    : Text(
                        name.characters.first.toUpperCase(),
                        style: WayFonts.display(size: 15, color: c.ink),
                      ),
              ),
            ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        _TodayCard(
          score: score,
          done: done,
          total: scheduled.length,
          place: place,
          onOpenPlaces: onOpenPlaces,
        ),
        const SizedBox(height: 12),
        const _BonusBar(),
        const SizedBox(height: 12),
        // Il grafico e' il rinforzo principale: sempre visibile, niente flip.
        _ChartGlance(data: data),
        const SizedBox(height: 22),
        if (data.reviewAvailable) ...[
          _ReviewBanner(
            onOpen: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReviewScreen()),
            ),
          ),
          const SizedBox(height: 16),
        ],
        SectionLabel(context.s.todayExecution),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Segmented<HomeFilter>(
                values: HomeFilter.values,
                labels: [context.s.filterAvailable, context.s.filterAll],
                selected: filter,
                onChanged: (f) =>
                    ref.read(homeFilterProvider.notifier).state = f,
              ),
            ),
            if (hiddenCount > 0) ...[
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () =>
                    ref.read(appProvider.notifier).showHiddenToday(),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.visibility_outlined, size: 15, color: c.inkFaint),
                  const SizedBox(width: 4),
                  Text('$hiddenCount',
                      style: WayFonts.mono(size: 11, color: c.inkFaint)),
                ]),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (tasks.isEmpty)
          EmptyStateBox(
            icon: Icons.checklist_outlined,
            title: scheduled.isEmpty
                ? context.s.freeDay
                : context.s.nothingHere,
            body: scheduled.isEmpty
                ? context.s.emptyEnvBody
                : context.s.emptyFilterBody,
          )
        else if (filter == HomeFilter.disponibili)
          for (final task in tasks)
            Dismissible(
              key: ValueKey('hide-${task.id}'),
              direction: DismissDirection.horizontal,
              onDismissed: (_) =>
                  ref.read(appProvider.notifier).hideTaskToday(task.id),
              background: _hideBackground(context, Alignment.centerLeft),
              secondaryBackground:
                  _hideBackground(context, Alignment.centerRight),
              child: _taskCard(context, ref, data, task, today),
            )
        else
          ..._groupedAll(context, ref, data, tasks, today),
        const SizedBox(height: 22),
      ],
    ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.score,
    required this.done,
    required this.total,
    required this.place,
    required this.onOpenPlaces,
  });

  final int score;
  final int done;
  final int total;
  final Place? place;
  final VoidCallback onOpenPlaces;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final today = Dates.today();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
        children: [
          ProgressRing(key: ringKey, percent: score),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${context.s.daysLong[Dates.weekdayIndex(today)]}, '
                  '${today.day} ${context.s.months[today.month - 1]}',
                  style: WayFonts.ui(size: 11.5, color: c.inkFaint),
                ),
                const SizedBox(height: 3),
                Text(
                  context.s.doneOfTotal(done, total),
                  style: WayFonts.display(size: 16, color: c.ink),
                ),
                const SizedBox(height: 9),
                GestureDetector(
                  onTap: onOpenPlaces,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 14, 9),
                    decoration: BoxDecoration(
                      color: c.surface3,
                      border: Border.all(color: c.line),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          place == null
                              ? Icons.hub_outlined
                              : placeGlyph(place!.glyphKey),
                          size: 14,
                          color: c.accent,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            place?.name ?? 'Core Session',
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.ui(
                              size: 12,
                              weight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
          ),
          const SizedBox(height: 14),
          const _ToCure(),
        ],
      ),
    );
  }
}

/// Sotto la card: cosa curare per ripristinare la salute dell'ambiente. Elenca
/// le task in scope piu' arrugginite (peggiori prima), toccabili per aprirle.
/// Se l'ambiente e' sano, lo dice e basta.
class _ToCure extends ConsumerWidget {
  const _ToCure();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final rusty = data.rustyInScope();
    if (rusty.isEmpty) {
      return Row(children: [
        Icon(Icons.eco_outlined, size: 13, color: c.easy),
        const SizedBox(width: 6),
        Text(context.s.envHealthy,
            style: WayFonts.mono(
                size: 10, weight: FontWeight.w600, color: c.inkFaint)),
      ]);
    }
    final shown = rusty.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.s.toCureCaps, style: WayFonts.label(size: 9, color: c.inkFaint)),
        const SizedBox(height: 3),
        Text(context.s.rustyAction,
            style: WayFonts.mono(size: 10, color: c.inkSoft)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final t in shown)
              Semantics(
                button: true,
                label: context.s.rustyChipLabel(
                    t.name, ((1 - data.derivedRust(t).clamp(0.0, 1.0)) * 100).round()),
                excludeSemantics: true,
                onTap: () => showTaskDetailSheet(context, ref, t),
                child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showTaskDetailSheet(context, ref, t),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 11, 6),
                  decoration: BoxDecoration(
                    color: c.surface3,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.line),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: RustDot.colorFor(
                            context, data.derivedRust(t).clamp(0.0, 1.0)),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(t.name,
                        style: WayFonts.ui(
                            size: 12, weight: FontWeight.w600, color: c.ink)),
                  ]),
                ),
              ),
              ),
            if (rusty.length > shown.length)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                child: Text('+${rusty.length - shown.length}',
                    style: WayFonts.mono(
                        size: 11, weight: FontWeight.w700, color: c.inkFaint)),
              ),
          ],
        ),
      ],
    );
  }
}

/// Grafico "andamento" per il lato retro della card in alto, con selettore
/// del timeframe (settimana/mese/anno).
class _ChartGlance extends ConsumerStatefulWidget {
  const _ChartGlance({required this.data});

  final AppData data;

  @override
  ConsumerState<_ChartGlance> createState() => _ChartGlanceState();
}

class _ChartGlanceState extends ConsumerState<_ChartGlance> {
  /// Mostra la linea di base (% senza bonus): la distanza dalla linea piena
  /// e' la quota del bonus costanza.
  bool _showBase = false;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final c = context.c;
    final today = Dates.today();
    final values = <double?>[]; // % del giorno (bonus effettivo incluso)
    final base = <double?>[]; //   % senza bonus
    final labels = <String>[];
    double? dayVal(DateTime day) => data.dayPercentSabus(day)?.toDouble();
    double? dayBase(DateTime day) => data.dayBasePct(day);
    double? avg(Iterable<double?> xs) {
      final v = xs.whereType<double>().toList();
      return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }

    switch (data.range) {
      case TrendRange.week:
        for (var i = 6; i >= 0; i--) {
          final day = Dates.addDays(today, -i);
          values.add(dayVal(day));
          base.add(dayBase(day));
          labels.add(context.s.daysShort[Dates.weekdayIndex(day)]);
        }
      case TrendRange.month:
        // Candele da 2 giorni: 30 giorni -> 15 punti.
        for (var b = 14; b >= 0; b--) {
          final d0 = Dates.addDays(today, -(b * 2));
          final d1 = Dates.addDays(today, -(b * 2 + 1));
          final days = b == 0 ? [d0] : [d0, d1];
          values.add(avg(days.map(dayVal)));
          base.add(avg(days.map(dayBase)));
          labels.add(b % 3 == 0 ? '${(b == 0 ? d0 : d1).day}' : '');
        }
      case TrendRange.year:
        final hist = adaptiveHistory(
          firstDay: data.firstLoggedDay,
          today: today,
          value: dayVal,
          months: context.s.months,
        );
        final histBase = adaptiveHistory(
          firstDay: data.firstLoggedDay,
          today: today,
          value: dayBase,
          months: context.s.months,
        );
        values.addAll(hist.values);
        base.addAll(histBase.values);
        labels.addAll(hist.labels);
    }
    final marks = _showBase ? base : null;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(color: c.lineSoft),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.s.trend,
            style: WayFonts.label(color: c.inkFaint, size: 9.5)),
        const SizedBox(height: 10),
        Segmented<TrendRange>(
          values: TrendRange.values,
          labels: TrendRange.values
              .map((r) => switch (r) {
                    TrendRange.week => context.s.rangeWeek,
                    TrendRange.month => context.s.rangeMonth,
                    TrendRange.year => context.s.rangeYear,
                  })
              .toList(),
          selected: data.range,
          onChanged: (r) => ref.read(appProvider.notifier).setRange(r),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _showBase = !_showBase),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(
                  _showBase ? Icons.visibility : Icons.visibility_outlined,
                  size: 13,
                  color: _showBase ? c.accent : c.inkFaint),
              const SizedBox(width: 5),
              Text(context.s.chartWithoutBonus,
                  style: WayFonts.mono(
                      size: 9.5,
                      weight: FontWeight.w700,
                      color: _showBase ? c.accent : c.inkFaint)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 300),
          child: SmoothLineChart(
            key: ValueKey(data.range),
            values: values,
            marks: marks,
            labels: labels,
            // Stessa unita' dell'anello: la % del giorno, guida a 100%.
            guide: 100,
            guideLabel: '100%',
            height: 140,
            format: (v) => '${v.round()}%',
          ),
        ),
      ]),
    );
  }
}
class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.accentTint,
          border: Border.all(color: c.accentSoft),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(children: [
          Icon(Icons.history_toggle_off, color: c.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.s.yesterdayReview,
                  style: WayFonts.ui(size: 14, weight: FontWeight.w700, color: c.ink)),
              Text(context.s.reviewSubtitle,
                  style: WayFonts.mono(size: 10.5, color: c.inkSoft)),
            ]),
          ),
          Icon(Icons.chevron_right, color: c.inkFaint),
        ]),
      ),
    );
  }
}

class _MaintenanceRow extends ConsumerWidget {
  const _MaintenanceRow({required this.task, required this.day});
  final Task task;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final mask = data.valueOf(task, day).toInt();
    final compromised = mask != 0;
    final evolve = evolveControl(context, ref, task, data);
    bool broken(int i) => (mask & (1 << i)) != 0;
    final expanded = ref.watch(expandedCardsProvider).contains(task.id);
    final up = expanded ? _upgradeLine(context, data, task) : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleExpanded(ref, task.id),
      child: Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: compromised ? c.hardTint : c.surface2,
        border: Border.all(color: compromised ? c.hard : c.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _cardIcon(context, task, fg: compromised ? c.hard : null),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _nameRow(context, task),
                  const SizedBox(height: 7),
                  _compressedLine(context, data, task, day),
                  AnimatedSize(
                    duration: MediaQuery.of(context).disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: up == null
                        ? const SizedBox(height: 0)
                        : Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: up,
                          ),
                  ),
                ]),
          ),
          const SizedBox(width: 10),
          evolve ??
              Icon(compromised ? Icons.cancel : Icons.verified,
                  color: compromised ? c.hard : c.easy, size: 22),
        ]),
        if (task.criteria.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (var i = 0; i < task.criteria.length; i++)
              GestureDetector(
                onTap: () => ref
                    .read(appProvider.notifier)
                    .toggleMaintenanceCondition(task, i, day: day),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: broken(i) ? c.hardTint : c.surface,
                    border: Border.all(color: broken(i) ? c.hard : c.line),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(broken(i) ? Icons.close : Icons.check,
                        size: 14, color: broken(i) ? c.hard : c.easy),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(task.criteria[i].text,
                          style: WayFonts.ui(
                              size: 12,
                              color: broken(i) ? c.hard : c.inkSoft,
                              decoration: broken(i)
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none)),
                    ),
                  ]),
                ),
              ),
          ]),
        ],
      ]),
    ),
    );
  }
}

class _AbstinenceRow extends ConsumerWidget {
  const _AbstinenceRow({required this.task, required this.day});
  final Task task;
  final DateTime day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final relapsed = data.valueOf(task, day) != 0;
    final streak = data.derivedStreak(task);
    final evolve = evolveControl(context, ref, task, data);

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: relapsed ? c.hardTint : c.surface2,
        border: Border.all(color: relapsed ? c.hard : c.line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        _cardIcon(context, task, fg: relapsed ? c.hard : null),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _nameRow(context, task),
                const SizedBox(height: 6),
                Row(children: [
                  Icon(Icons.local_fire_department,
                      size: 12, color: relapsed ? c.inkFaint : c.easy),
                  const SizedBox(width: 3),
                  Text(
                      relapsed
                          ? context.s.relapseToday
                          : context.s.cleanStreak(streak,
                              data.abstinenceRewardOn(task, day)
                                  .toStringAsFixed(1)),
                      style: WayFonts.mono(
                          size: 10.5, color: relapsed ? c.hard : c.easy)),
                ]),
              ]),
        ),
        const SizedBox(width: 10),
        evolve ??
            GestureDetector(
              onTap: () =>
                  ref.read(appProvider.notifier).toggleAbstinence(task, day: day),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: relapsed ? c.surface : c.hardTint,
                  border: Border.all(color: relapsed ? c.line : c.hard),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(relapsed ? context.s.cancel : context.s.relapse,
                    style: WayFonts.mono(
                        size: 11,
                        weight: FontWeight.w700,
                        color: relapsed ? c.inkSoft : c.hard)),
              ),
            ),
      ]),
    );
  }
}

class _ExecutionRow extends ConsumerWidget {
  const _ExecutionRow({
    super.key,
    required this.task,
    required this.day,
    required this.onCommit,
  });

  final Task task;
  final DateTime day;
  final ValueChanged<double> onCommit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final value = data.valueOf(task, day);
    final percent = data.percentOf(task, day);
    final complete = percent >= 100;
    final step = task.target >= 20 ? 5.0 : (task.target >= 8 ? 1.0 : 0.5);
    final evolve = evolveControl(context, ref, task, data);
    final measure = task.kind == TaskKind.measure;
    final earned = measure
        ? data.pointsAtValue(task, value + step) -
            data.pointsAtValue(task, value)
        : 0.0;
    final expanded = ref.watch(expandedCardsProvider).contains(task.id);
    final up = expanded ? _upgradeLine(context, data, task) : null;

    // Codipendenza: la riga di stato spiega la finestra. Il blocco effettivo
    // del controllo lo gestisce _lockedWrap tramite inWindowNow().
    final win = data.windowNow(task);
    final alreadyDone = measure ? value >= task.target : value > 0;
    final gated = task.isCodependent && !win.open && !alreadyDone;
    final failed = data.windowPassedToday(task); // finestra chiusa, non completata
    final trigName = task.isCodependent
        ? (data.taskById(task.triggerId ?? '')?.name ?? '')
        : '';
    String two(int n) => n.toString().padLeft(2, '0');
    // Finestra aperta: timer compatto ("21m · 08:46") che entra anche nelle
    // card strette delle number; diventa rosso negli ultimi 15 minuti.
    final nowMin = DateTime.now().hour * 60 + DateTime.now().minute;
    final left = win.open && win.closesAt != null
        ? (win.closesAt! - nowMin).clamp(0, 24 * 60)
        : null;
    final closeTime = win.closesAt == null
        ? ''
        : '${two((win.closesAt! ~/ 60) % 24)}:${two(win.closesAt! % 60)}';
    final urgent = left != null && left <= 15;
    final codepStatus = !task.isCodependent || alreadyDone
        ? null
        : (!win.open
            ? context.s.codepWaiting(trigName)
            : (left != null
                ? context.s.codepTimer(fmtLeft(left), closeTime)
                : context.s.codepUnlocked));
    final codepSemantics = left != null
        ? context.s.codepOpenUntil(closeTime)
        : codepStatus;
    final codepColor = gated ? c.inkFaint : (urgent ? c.hard : c.accent);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleExpanded(ref, task.id),
      child: Container(
      key: taskAnchorKey(task.id),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border.all(
            color: failed ? c.hard : (complete ? c.accentSoft : c.line)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        _cardIcon(context, task),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _nameRow(context, task,
                    trailing: measure
                        ? '${fmtNum(value)}/${fmtNum(task.target)}'
                        : null,
                    dim: complete),
                const SizedBox(height: 7),
                _compressedLine(context, data, task, day),
                if (failed) ...[
                  const SizedBox(height: 5),
                  Row(children: [
                    Icon(Icons.error_outline_rounded, size: 11, color: c.hard),
                    const SizedBox(width: 4),
                    Text(context.s.windowFailed,
                        style: WayFonts.mono(size: 9.5, color: c.hard)),
                  ]),
                ] else if (codepStatus != null) ...[
                  const SizedBox(height: 5),
                  Semantics(
                    label: codepSemantics,
                    excludeSemantics: true,
                    child: Row(children: [
                      Icon(gated ? Icons.lock_clock : Icons.hourglass_bottom,
                          size: 11, color: codepColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(codepStatus,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: WayFonts.mono(
                                size: 9.5,
                                weight: urgent ? FontWeight.w700 : FontWeight.w400,
                                color: codepColor)),
                      ),
                    ]),
                  ),
                ],
                AnimatedSize(
                  duration: MediaQuery.of(context).disableAnimations
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: up == null
                      ? const SizedBox(height: 0)
                      : Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: up,
                        ),
                ),
              ]),
        ),
        const SizedBox(width: 10),
        if (evolve != null)
          evolve
        else if (!measure)
          CheckButton(
              on: value > 0,
              label: task.name,
              onTap: () => onCommit(value > 0 ? 0 : 1))
        else
          Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                StepperControl(
                  value: value,
                  onMinus: () =>
                      onCommit((value - step).clamp(0, double.infinity)),
                  onPlus: () => onCommit(value + step),
                ),
                if (earned > 0) ...[
                  const SizedBox(height: 3),
                  Text('+${earned.toStringAsFixed(1)}',
                      style: WayFonts.mono(size: 9, color: c.accent)),
                ],
              ]),
      ]),
    ),
    );
  }
}




/// Pulsante d'azione (Level up / Rivedi / Archivia) da mostrare nella card al
/// posto dei controlli, quando la task e' in stato di evoluzione. null altrimenti.
Widget? evolveControl(
    BuildContext context, WidgetRef ref, Task task, AppData data) {
  final c = context.c;
  if (data.abstinenceConcluded(task)) {
    return _EvolvePill(
      label: context.s.archive,
      icon: Icons.emoji_events_outlined,
      color: c.easy,
      onTap: () => ref.read(appProvider.notifier).archiveTask(task),
    );
  }
  if (data.reconfigReady(task)) {
    return _EvolvePill(
      label: context.s.reconfigure,
      icon: Icons.build_outlined,
      color: c.hard,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) =>
              TaskEditorScreen(taskId: task.id, mode: TaskEditMode.reconfig))),
    );
  }
  if (data.upgradeReady(task)) {
    final scripted = task.isPackTask;
    return _EvolvePill(
      label: context.s.levelUp,
      icon: Icons.trending_up,
      color: c.accent,
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => scripted
              ? PackUpgradeScreen(taskId: task.id)
              : TaskEditorScreen(taskId: task.id, mode: TaskEditMode.upgrade))),
    );
  }
  return null;
}

class _EvolvePill extends StatelessWidget {
  const _EvolvePill({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pill = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          border: Border.all(color: color.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(label,
              style:
                  WayFonts.mono(size: 11, weight: FontWeight.w700, color: color)),
        ]),
      ),
    );
    if (MediaQuery.of(context).disableAnimations) return pill;
    // Entra con un piccolo "pop" quando l'upgrade/reconfig diventa disponibile.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutBack,
      builder: (ctx, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.scale(scale: 0.85 + 0.15 * t, child: child),
      ),
      child: pill,
    );
  }
}

/// Sfondo mostrato durante lo swipe di una card per nasconderla.
Widget _hideBackground(BuildContext context, Alignment align) {
  final c = context.c;
  return Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.symmetric(horizontal: 22),
    alignment: align,
    decoration: BoxDecoration(
      color: c.surface3,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.visibility_off_outlined, size: 18, color: c.inkFaint),
        const SizedBox(width: 6),
        Text(context.s.hide,
            style: WayFonts.mono(
                size: 11, weight: FontWeight.w700, color: c.inkFaint)),
      ],
    ),
  );
}


/// Task fuori dalla finestra oraria: mostrata ma "bloccata" (attenuata e non toccabile).
Widget _lockedWrap(bool locked, Widget child) => locked
    ? Opacity(opacity: 0.45, child: IgnorePointer(child: child))
    : child;


/// Bonus costanza di oggi, ben visibile: e' il rinforzo della costanza.
/// Mostra il bonus attivo e, se la ruggine ne mette in pausa una parte,
/// quanto e quale task curare per sbloccarlo.
class _BonusBar extends ConsumerWidget {
  const _BonusBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    final today = Dates.today();
    final full = data.dayBonusFraction(today);
    final active = (data.dayBonusEffective(today) * 100).round();
    final paused = (data.dayBonusPaused(today) * 100).round();
    final rusty = data.rustyInScope();
    final String note;
    final Color noteColor;
    if (full <= 0.001) {
      note = context.s.bonusNone;
      noteColor = c.inkFaint;
    } else if (paused >= 1 && rusty.isNotEmpty) {
      note = context.s.bonusPausedFor(
          paused, rusty.first.name, data.rustRepairsLeft(rusty.first));
      noteColor = c.hard;
    } else {
      note = context.s.bonusFull;
      noteColor = c.easy;
    }
    return Semantics(
      container: true,
      label: '${context.s.bonusLabel} +$active%. $note',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: paused >= 1 && rusty.isNotEmpty
            ? () => showTaskDetailSheet(context, ref, rusty.first)
            : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: c.surface2,
            border: Border.all(
                color: paused >= 1 ? c.hard.withValues(alpha: 0.5) : c.lineSoft),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: active > 0 ? c.easyTint : c.surface3,
                  shape: BoxShape.circle),
              child: Icon(Icons.bolt,
                  size: 20, color: active > 0 ? c.easy : c.inkFaint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.s.bonusLabel,
                      style: WayFonts.label(color: c.inkFaint, size: 9)),
                  const SizedBox(height: 4),
                  Text(note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: WayFonts.ui(size: 12, color: noteColor)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('+$active%',
                  style: WayFonts.display(
                      size: 22, color: active > 0 ? c.easy : c.inkFaint)),
              if (paused >= 1)
                Text('+$paused%',
                    style: WayFonts.mono(size: 11, color: c.hard).copyWith(
                        decoration: TextDecoration.lineThrough)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Icona quadrata arrotondata, stile unico per tutte le card.
Widget _cardIcon(BuildContext context, Task task, {Color? fg}) {
  final colors = difficultyColors(context, task.difficulty);
  return Container(
    width: 38,
    height: 38,
    alignment: Alignment.center,
    decoration:
        BoxDecoration(color: colors.bg, borderRadius: BorderRadius.circular(12)),
    child: Icon(taskIcon(task.iconKey), size: 19, color: fg ?? colors.fg),
  );
}

/// Riga identita': nome prominente + livello (+ eventuale valore/target).
Widget _nameRow(BuildContext context, Task task, {String? trailing, bool dim = false}) {
  final c = context.c;
  return Row(children: [
    Flexible(
      child: Text(task.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: WayFonts.ui(
              size: 14,
              weight: FontWeight.w800,
              color: dim ? c.inkSoft : c.ink,
              height: 1.2)),
    ),
    const SizedBox(width: 7),
    RustDot(task: task),
    const SizedBox(width: 7),
    Text('LV${task.level}', style: WayFonts.mono(size: 10, color: c.inkFaint)),
    if (trailing != null) ...[
      const SizedBox(width: 7),
      Text(trailing, style: WayFonts.mono(size: 10, color: c.inkFaint)),
    ],
  ]);
}

/// Riga progressione: streak + barra-regalo verso l'upgrade + quanto manca + regalo.
void _toggleExpanded(WidgetRef ref, String id) {
  final n = ref.read(expandedCardsProvider.notifier);
  final s = {...n.state};
  if (!s.remove(id)) s.add(id);
  n.state = s;
}

/// Barra di completamento (progresso verso il target) per i number.
/// Il riempimento si anima fino al nuovo valore.
class _CompletionBar extends StatelessWidget {
  const _CompletionBar({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final f = fraction.clamp(0.0, 1.0);
    final noAnim = MediaQuery.of(context).disableAnimations;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          return Stack(children: [
            Positioned.fill(
                child: ColoredBox(color: c.inkFaint.withValues(alpha: 0.18))),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: f),
                duration:
                    noAnim ? Duration.zero : const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                builder: (ctx, val, _) =>
                    SizedBox(width: w * val, child: ColoredBox(color: color)),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}

/// Riga COMPRESSA (breve termine): streak + barra di completamento per i
/// number; per le altre solo lo streak.
Widget _compressedLine(
    BuildContext context, AppData data, Task task, DateTime day) {
  final c = context.c;
  final streak = data.derivedStreak(task);
  final measure = task.kind == TaskKind.measure;
  return Row(children: [
    Icon(Icons.local_fire_department,
        size: 12, color: streak > 0 ? c.accent : c.inkFaint),
    const SizedBox(width: 3),
    Text('$streak', style: WayFonts.mono(size: 10.5, color: c.inkSoft)),
    const SizedBox(width: 9),
    if (measure)
      Expanded(
        child: _CompletionBar(
            fraction: data.percentOf(task, day) / 100, color: c.accent),
      )
    else
      const Spacer(),
  ]);
}

Widget? _upgradeLine(BuildContext context, AppData data, Task task) {
  final c = context.c;
  final upgradeable =
      task.kind != TaskKind.abstinence && !task.archived && !task.locked;
  if (!upgradeable || data.upgradeReady(task)) return null;
  final base = data.upgradeThreshold(task);
  final rem = data.upgradeRemaining(task);
  final streak = data.derivedStreak(task);
  final early = data.earlyUpgradeAvailable(task);
  final hint = data.upgradeHint(task);
  final suggested = early && hint != null;
  final bar = Row(children: [
    Expanded(
      child: _GiftBar(
          succ: streak,
          effective: base,
          base: base,
          color: c.accent,
          gift: c.easy),
    ),
    const SizedBox(width: 8),
    Text('↑$rem',
        style:
            WayFonts.mono(size: 10, weight: FontWeight.w700, color: c.accent)),
    if (early) ...[
      const SizedBox(width: 8),
      _EarlyUpgradeChip(task: task, highlighted: suggested),
    ],
  ]);
  if (!suggested) return bar;
  final reason = switch (hint) {
    UpgradeHint.raiseTarget => context.s.hintRaiseTarget,
    UpgradeHint.narrowWindow => context.s.hintNarrowWindow,
    UpgradeHint.harderCriteria => context.s.hintHarderCriteria,
  };
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    bar,
    const SizedBox(height: 5),
    Text(reason, style: WayFonts.mono(size: 10, color: c.easy)),
  ]);
}

/// "Sali ora" anticipato: evidenziato quando i segnali dicono che la task e'
/// gia' facile, discreto altrimenti. Apre l'editor di upgrade precompilato.
class _EarlyUpgradeChip extends StatelessWidget {
  const _EarlyUpgradeChip({required this.task, required this.highlighted});
  final Task task;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void open() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => task.isPackTask
            ? PackUpgradeScreen(taskId: task.id)
            : TaskEditorScreen(taskId: task.id, mode: TaskEditMode.upgrade)));
    return Semantics(
      button: true,
      label: context.s.levelUpNowFor(task.name),
      hint: highlighted ? context.s.levelUpSuggestedHint : null,
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        // Pillola piccola, area di tocco da 48 (minimo consigliato).
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(
            widthFactor: 1,
            child: Container(
          padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
          decoration: BoxDecoration(
            color: highlighted ? c.easy : Colors.transparent,
            border: Border.all(color: highlighted ? c.easy : c.line),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.trending_up,
                size: 12, color: highlighted ? c.surface : c.inkSoft),
            const SizedBox(width: 4),
            Text(context.s.levelUpNow,
                style: WayFonts.mono(
                    size: 10,
                    weight: FontWeight.w700,
                    color: highlighted ? c.surface : c.inkSoft)),
          ]),
        ),
          ),
        ),
      ),
    );
  }
}

/// Barra a lunghezza fissa (0 -> soglia): track sempre visibile, progresso
/// reale da sinistra.
class _GiftBar extends StatelessWidget {
  const _GiftBar({
    required this.succ,
    required this.effective,
    required this.base,
    required this.color,
    required this.gift,
  });
  final int succ, effective, base;
  final Color color, gift;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final b = base <= 0 ? 1 : base;
    final realF = (succ / b).clamp(0.0, 1.0);
    final giftF = ((base - effective) / b).clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 6,
        child: LayoutBuilder(builder: (ctx, cons) {
          final w = cons.maxWidth;
          return Stack(children: [
            Positioned.fill(
                child: ColoredBox(color: c.inkFaint.withValues(alpha: 0.18))),
            if (giftF > 0)
              Positioned(
                right: 0, top: 0, bottom: 0,
                width: w * giftF,
                child: ColoredBox(color: gift.withValues(alpha: 0.6)),
              ),
            if (realF > 0)
              Positioned(
                left: 0, top: 0, bottom: 0,
                width: w * realF,
                child: ColoredBox(color: color),
              ),
          ]);
        }),
      ),
    );
  }
}


/// Ordine di raggruppamento delle card per tipo in Home.
int _kindOrder(TaskKind k) => switch (k) {
      TaskKind.complete => 0,
      TaskKind.measure => 1,
      TaskKind.maintenance => 2,
      TaskKind.abstinence => 3,
    };

/// Minuti rimasti in forma compatta: "21m", "1h 05m".
String fmtLeft(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m.toString().padLeft(2, '0')}m';
}
