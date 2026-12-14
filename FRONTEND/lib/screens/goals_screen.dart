import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/dates.dart';
import '../data/goal_catalog.dart';
import '../data/packs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/goal_engine.dart';
import '../models/goals.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'weekly_recap_screen.dart';

// Tab Obiettivi (docs/obiettivi.md). Testi it/en: le altre lingue ricadono
// sull'inglese, come il resto dei contenuti nuovi.

String tr(BuildContext context, String it, String en) =>
    context.s.lang == AppLang.it ? it : en;

String _date(BuildContext context, DateTime d) {
  const it = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final m = (context.s.lang == AppLang.it ? it : en)[d.month - 1];
  return '${d.day} $m ${d.year}';
}

String _val(Goal g, double v) {
  if (g.family == GoalFamily.identity) return '${(v * 100).round()}%';
  return '${fmtNum(v)} ${g.unit}';
}

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final pause = data.activePause;
    final active = data.goals.where((g) => g.status != GoalStatus.paused);
    final paused = data.goals.where((g) => g.status == GoalStatus.paused);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          eyebrow: tr(context, 'Risultati', 'Results'),
          title: tr(context, 'Obiettivi', 'Goals'),
          trailing: IconButton(
            tooltip: tr(context, 'Pausa dell’app', 'Pause the app'),
            icon: Icon(
                pause == null ? Icons.pause_circle_outline : Icons.play_circle_outline,
                color: c.inkSoft),
            onPressed: () => _pauseSheet(context, ref),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              if (pause != null) ...[
                _PauseCard(pause: pause),
                const SizedBox(height: 12),
              ],
              if (data.recapAvailable) ...[
                _Card(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => const WeeklyRecapScreen())),
                  child: Row(children: [
                    Icon(Icons.auto_graph_rounded, color: c.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr(context, 'Riepilogo della settimana', 'Weekly recap'),
                                style: WayFonts.ui(
                                    size: 15, weight: FontWeight.w700, color: c.ink)),
                            Text(
                                tr(context, 'Obiettivi, volume, record e ruggine',
                                    'Goals, volume, records and rust'),
                                style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
                          ]),
                    ),
                    Icon(Icons.chevron_right, color: c.inkFaint),
                  ]),
                ),
                const SizedBox(height: 12),
              ],
              PrimaryButton(
                label: tr(context, 'Nuovo obiettivo', 'New goal'),
                icon: Icons.add_rounded,
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const GoalCatalogScreen())),
              ),
              const SizedBox(height: 14),
              if (data.goals.isEmpty)
                EmptyStateBox(
                  icon: Icons.flag_outlined,
                  title: tr(context, 'Nessun obiettivo', 'No goals yet'),
                  body: tr(
                      context,
                      'Un obiettivo è un risultato che alla fine hai in mano. Le task sono la strada.',
                      'A goal is a result you end up holding. Tasks are the road.'),
                ),
              for (final g in active) ...[
                _GoalCard(goal: g),
                const SizedBox(height: 10),
              ],
              if (paused.isNotEmpty) ...[
                const SizedBox(height: 8),
                SectionLabel(tr(context, 'In pausa', 'Paused')),
                for (final g in paused) ...[
                  Opacity(opacity: 0.55, child: _GoalCard(goal: g)),
                  const SizedBox(height: 10),
                ],
              ],
              const SizedBox(height: 10),
              const BadgesSection(),
            ],
          ),
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface2,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: c.line),
            borderRadius: BorderRadius.circular(16),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PauseCard extends ConsumerWidget {
  const _PauseCard({required this.pause});
  final AppPause pause;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    return _Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr(context, 'App in pausa', 'App paused'),
            style: WayFonts.ui(size: 15, weight: FontWeight.w700, color: c.ink)),
        const SizedBox(height: 4),
        Text(
            tr(context,
                'Core e ambienti sono congelati: streak, ruggine e scadenze sono ferme.',
                'Core and environments are frozen: streaks, rust and deadlines are on hold.'),
            style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
        const SizedBox(height: 10),
        GhostButton(
          label: tr(context, 'Riprendi da oggi', 'Resume from today'),
          icon: Icons.play_arrow_rounded,
          onPressed: () => ref.read(appProvider.notifier).endPause(),
        ),
      ]),
    );
  }
}

void _pauseSheet(BuildContext context, WidgetRef ref) {
  final data = ref.read(appProvider);
  final n = ref.read(appProvider.notifier);
  if (data.activePause != null) {
    n.endPause();
    showToast(context, tr(context, 'Si riparte da oggi', 'Resuming from today'));
    return;
  }
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(context, 'Mettere in pausa l’app?', 'Pause the app?')),
      content: Text(tr(
          context,
          'Per vacanze o malattia. Core e ambienti si congelano finché non riprendi: niente streak spezzate, niente ruggine, scadenze spostate.',
          'For holidays or illness. Core and environments freeze until you resume: no broken streaks, no rust, deadlines moved.')),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr(context, 'Annulla', 'Cancel'))),
        TextButton(
            onPressed: () {
              n.startManualPause();
              Navigator.of(ctx).pop();
            },
            child: Text(tr(context, 'Metti in pausa', 'Pause'))),
      ],
    ),
  );
}

/// "Bentornato" dopo una pausa per inattivita' (spec 16).
Future<void> showWelcomeBack(BuildContext context, WidgetRef ref) async {
  final p = ref.read(appProvider).pauseToAcknowledge;
  if (p == null) return;
  final from = Dates.parse(p.from), to = Dates.parse(p.to!);
  final days = to.difference(from).inDays + 1;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(context, 'Bentornato', 'Welcome back')),
      content: Text(tr(
          context,
          'L’app era ferma dal ${_date(context, from)} ($days giorni). Abbiamo congelato core e ambienti: streak, ruggine e scadenze degli obiettivi ripartono da oggi, dal punto in cui le avevi lasciate.',
          'The app was idle since ${_date(context, from)} ($days days). We froze core and environments: streaks, rust and goal deadlines restart today, from where you left them.')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(tr(context, 'Riparto', 'Let’s go')),
        ),
      ],
    ),
  );
  ref.read(appProvider.notifier).acknowledgePauses();
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = goal;
    final v = data.goalValue(g);
    final next = data.goalNextStep(g);
    final tpl = templateOf(g);
    return _Card(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => GoalDetailScreen(goalId: g.id))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(g.name,
                style: WayFonts.ui(size: 15.5, weight: FontWeight.w700, color: c.ink)),
          ),
          Text(tpl?.category(context.s.lang) ?? '',
              style: WayFonts.label(color: c.inkFaint)),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: data.goalProgress(g),
            minHeight: 6,
            backgroundColor: c.surface3,
            color: g.reachedOn != null ? c.easy : c.accent,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 2, children: [
          Text(
              g.family == GoalFamily.identity
                  ? tr(context, 'Albero ${_val(g, v)}', 'Tree ${_val(g, v)}')
                  : '${_val(g, v)} → ${_val(g, g.target)}',
              style: WayFonts.mono(size: 12, color: c.inkSoft)),
          if (g.reachedOn != null)
            Text(tr(context, 'Mantenimento', 'Maintenance'),
                style: WayFonts.mono(size: 11.5, color: c.easy))
          else if (next != null)
            Text(
                tr(context, 'prossimo ${_val(g, next.value)} · ${_date(context, data.goalStepDate(g, next))}',
                    'next ${_val(g, next.value)} · ${_date(context, data.goalStepDate(g, next))}'),
                style: WayFonts.mono(size: 11.5, color: c.inkFaint)),
        ]),
      ]),
    );
  }
}

// ---------------------------------------------------------------- catalogo

class GoalCatalogScreen extends ConsumerWidget {
  const GoalCatalogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final lang = context.s.lang;
    final data = ref.watch(appProvider);
    final used = {for (final g in data.goals) g.templateId};
    String section(GoalFamily f) => switch (f) {
          GoalFamily.result => tr(context, 'Risultati', 'Results'),
          GoalFamily.identity => tr(context, 'Identità', 'Identity'),
          GoalFamily.abstinence => tr(context, 'Smettere', 'Quit'),
        };
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(tr(context, 'Catalogo obiettivi', 'Goal catalog'),
            style: WayFonts.display(size: 18, color: c.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          Text(
              tr(context,
                  'Ogni obiettivo arriva con le sue task già scritte: una task di partenza che, salendo di livello, sblocca le altre.',
                  'Each goal comes with its tasks already written: a starting task that unlocks the others as it levels up.'),
              style: WayFonts.ui(size: 13, color: c.inkSoft)),
          const SizedBox(height: 14),
          for (final f in GoalFamily.values) ...[
            SectionLabel(section(f)),
            for (final t in goalTemplates.where((x) => x.family == f)) ...[
              Opacity(
                opacity: used.contains(t.id) ? 0.4 : 1,
                child: _Card(
                  onTap: used.contains(t.id)
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => GoalCreateScreen(template: t))),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(t.name(lang),
                                  style: WayFonts.ui(
                                      size: 15, weight: FontWeight.w700, color: c.ink))),
                          Text(t.category(lang),
                              style: WayFonts.label(color: c.inkFaint)),
                        ]),
                        const SizedBox(height: 4),
                        Text(t.description(lang),
                            style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
                        if (used.contains(t.id))
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(tr(context, 'Già attivo', 'Already active'),
                                style: WayFonts.mono(size: 11, color: c.inkFaint)),
                          ),
                      ]),
                ),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- creazione

class GoalCreateScreen extends ConsumerStatefulWidget {
  const GoalCreateScreen({super.key, required this.template});
  final GoalTemplate template;

  @override
  ConsumerState<GoalCreateScreen> createState() => _GoalCreateScreenState();
}

class _GoalCreateScreenState extends ConsumerState<GoalCreateScreen> {
  late final TextEditingController _start;
  late final TextEditingController _target;
  final _name = TextEditingController();
  int _tau = 14;
  String? _link;

  GoalTemplate get t => widget.template;

  @override
  void initState() {
    super.initState();
    _start = TextEditingController(text: fmtNum(t.defaultStart));
    _target = TextEditingController(text: fmtNum(t.defaultTarget));
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').trim());

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final lang = context.s.lang;
    final data = ref.watch(appProvider);
    final start = _num(_start) ?? t.defaultStart;
    final target = _num(_target) ?? t.defaultTarget;
    final isResult = t.family == GoalFamily.result;
    final isQuit = t.family == GoalFamily.abstinence;
    final quitTarget = (SabusScoring.absEndK * _tau).roundToDouble();
    // Anteprima: lo stesso calcolo della creazione.
    final preview = Goal(
      id: 'preview',
      templateId: t.id,
      name: '',
      family: t.family,
      eval: t.eval,
      curve: t.curve,
      valueMode: t.valueMode,
      start: isResult ? start : 0,
      target: isResult ? target : (isQuit ? quitTarget : 1),
      unit: t.unit(lang),
      createdOn: Dates.today(),
      horizonDays: t.initialHorizon(
          start, isResult ? target : (isQuit ? quitTarget : 1)),
      initialHorizonDays: 0,
      granularity: t.family == GoalFamily.identity ? 0.05 : t.granularity,
    );
    final steps = isQuit
        ? [
            for (var i = 1; i <= 3; i++)
              GoalStep(value: (_tau * i).toDouble(), atDay: (_tau * i).toDouble())
          ]
        : roadmap(preview);
    final end = Dates.addDays(Dates.today(), preview.horizonDays.round());
    final abstinences = [
      for (final x in data.tasks)
        if (x.kind == TaskKind.abstinence &&
            !x.archived &&
            data.goalOfTask(x) == null)
          x,
    ];
    final valid = !isResult || (start != target);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(t.name(lang), style: WayFonts.display(size: 18, color: c.ink)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          Text(t.description(lang), style: WayFonts.ui(size: 13, color: c.inkSoft)),
          const SizedBox(height: 16),
          if (isQuit) ...[
            SectionLabel(tr(context, 'Cosa vuoi smettere?', 'What do you want to quit?')),
            TextField(
              controller: _name,
              onChanged: (_) => setState(() {}),
              style: WayFonts.ui(color: c.ink),
              decoration: fieldDecoration(
                  context, tr(context, 'es. Smettere di fumare', 'e.g. Quit smoking')),
            ),
            const SizedBox(height: 14),
            SectionLabel(tr(context, 'Fase critica (τ)', 'Critical phase (τ)')),
            Wrap(spacing: 8, children: [
              for (final d in [7, 14, 21, 30])
                ChoiceChip(
                  label: Text(tr(context, '$d giorni', '$d days')),
                  selected: _tau == d,
                  onSelected: (_) => setState(() => _tau = d),
                ),
            ]),
            if (abstinences.isNotEmpty) ...[
              const SizedBox(height: 14),
              SectionLabel(tr(context, 'Oppure collega un’astinenza che hai già',
                  'Or link an abstinence you already have')),
              Wrap(spacing: 8, children: [
                for (final a in abstinences)
                  ChoiceChip(
                    label: Text(a.name),
                    selected: _link == a.id,
                    onSelected: (s) => setState(() {
                      _link = s ? a.id : null;
                      if (s) _tau = a.tau;
                    }),
                  ),
              ]),
            ],
          ],
          if (isResult) ...[
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionLabel(tr(context, 'Da dove parti', 'Where you start')),
                  TextField(
                    controller: _start,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: WayFonts.ui(color: c.ink),
                    decoration: fieldDecoration(context, t.unit(lang)),
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SectionLabel(tr(context, 'Dove vuoi arrivare', 'Where you want to get')),
                  TextField(
                    controller: _target,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: WayFonts.ui(color: c.ink),
                    decoration: fieldDecoration(context, t.unit(lang)),
                  ),
                ]),
              ),
            ]),
          ],
          const SizedBox(height: 18),
          SectionLabel(tr(context, 'Anteprima', 'Preview')),
          _Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (isResult || t.family == GoalFamily.identity)
                SizedBox(
                  height: 120,
                  child: CustomPaint(
                    painter: GoalChartPainter(
                      goal: preview,
                      colors: c,
                      steps: steps,
                      observations: const [],
                      nowDay: 0,
                    ),
                    size: Size.infinite,
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                  tr(context,
                      'Arrivo stimato: ${_date(context, end)} · ${steps.length} passi',
                      'Estimated arrival: ${_date(context, end)} · ${steps.length} steps'),
                  style: WayFonts.ui(size: 13.5, weight: FontWeight.w600, color: c.ink)),
              const SizedBox(height: 4),
              Text(
                  tr(context,
                      'È una stima di partenza, prudente e imprecisa: verrà corretta sui tuoi dati. Ogni passo è raggiungibile entro un mese.',
                      'It is a prudent, imprecise starting estimate: it will be corrected on your data. Each step is reachable within a month.'),
                  style: WayFonts.ui(size: 12, color: c.inkFaint)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in steps.take(8))
                  Pill(_val(preview, s.value)),
                if (steps.length > 8) const Pill('…'),
              ]),
            ]),
          ),
          const SizedBox(height: 18),
          SectionLabel(tr(context, 'Albero di task', 'Task tree')),
          _TreePreview(template: t, linkedValue: _link != null),
          const SizedBox(height: 22),
          PrimaryButton(
            label: tr(context, 'Crea obiettivo', 'Create goal'),
            icon: Icons.flag_rounded,
            onPressed: !valid || (isQuit && _name.text.trim().isEmpty && _link == null)
                ? null
                : () {
                    final n = ref.read(appProvider.notifier);
                    String? name;
                    if (isQuit) {
                      name = _name.text.trim().isEmpty
                          ? data.taskById(_link!)?.name
                          : _name.text.trim();
                    }
                    final id = n.createGoal(t,
                        start: start,
                        target: target,
                        name: name,
                        tau: _tau,
                        linkTaskId: _link);
                    Navigator.of(context).pop();
                    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
                        builder: (_) => GoalDetailScreen(goalId: id)));
                  },
          ),
        ],
      ),
    );
  }
}

class _TreePreview extends StatelessWidget {
  const _TreePreview({required this.template, this.linkedValue = false});
  final GoalTemplate template;
  final bool linkedValue;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final lang = context.s.lang;
    final unlockedBy = <String, (String, int)>{};
    for (final s in template.seeds) {
      for (var i = 0; i < s.upgrades.length; i++) {
        for (final k in s.upgrades[i].unlocks) {
          unlockedBy[k] = (s.name(lang), i + 1);
        }
      }
    }
    return Column(children: [
      for (final s in template.seeds)
        Padding(
          padding: EdgeInsets.only(left: s.root ? 0 : 18, bottom: 6),
          child: Row(children: [
            Icon(s.root ? Icons.circle : Icons.subdirectory_arrow_right_rounded,
                size: s.root ? 10 : 16, color: s.root ? c.accent : c.inkFaint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.root
                    ? s.name(lang)
                    : tr(context,
                        '${s.name(lang)} · al LV${unlockedBy[s.localKey]?.$2} di ${unlockedBy[s.localKey]?.$1}',
                        '${s.name(lang)} · at LV${unlockedBy[s.localKey]?.$2} of ${unlockedBy[s.localKey]?.$1}'),
                style: WayFonts.ui(size: 13, color: s.root ? c.ink : c.inkSoft),
              ),
            ),
            if (s.localKey == template.valueSeedKey)
              Pill(tr(context, 'valore', 'value')),
          ]),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- dettaglio

class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goalId});
  final String goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final g = data.goalById(goalId);
    if (g == null) {
      return Scaffold(backgroundColor: c.canvas, appBar: AppBar());
    }
    final v = data.goalValue(g);
    final steps = data.goalRoadmap(g);
    final next = data.goalNextStep(g);
    final valueTask = data.goalValueTask(g);
    final bench = data.goalBenchmark(g);
    final obs = data.goalObservations(g);
    final drift = g.horizonDays - g.initialHorizonDays;
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.canvas,
        title: Text(g.name, style: WayFonts.display(size: 18, color: c.ink)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (a) async {
              final n = ref.read(appProvider.notifier);
              if (a == 'pause') n.toggleGoalPaused(g.id);
              if (a == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(tr(context, 'Eliminare l’obiettivo?', 'Delete the goal?')),
                    content: Text(tr(context,
                        'Spariscono anche le task del suo albero.',
                        'Its tree tasks are removed too.')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: Text(tr(context, 'Annulla', 'Cancel'))),
                      TextButton(
                          onPressed: () => Navigator.of(ctx).pop(true),
                          child: Text(tr(context, 'Elimina', 'Delete'))),
                    ],
                  ),
                );
                if (ok == true && context.mounted) {
                  Navigator.of(context).pop();
                  n.removeGoal(g.id);
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: 'pause',
                  child: Text(g.status == GoalStatus.paused
                      ? tr(context, 'Riattiva', 'Resume')
                      : tr(context, 'Metti in pausa', 'Pause'))),
              PopupMenuItem(
                  value: 'delete', child: Text(tr(context, 'Elimina', 'Delete'))),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
        children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, children: [
            Text(_val(g, v), style: WayFonts.display(size: 30, color: c.ink)),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(
                  g.family == GoalFamily.identity
                      ? tr(context, 'dell’albero', 'of the tree')
                      : '→ ${_val(g, g.target)}',
                  style: WayFonts.mono(size: 13, color: c.inkFaint)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              g.reachedOn != null
                  ? tr(context, 'Raggiunto il ${_date(context, Dates.parse(g.reachedOn!))}: ora è mantenimento.',
                      'Reached on ${_date(context, Dates.parse(g.reachedOn!))}: now it is maintenance.')
                  : tr(context,
                      'Atteso oggi dalla curva: ${_val(g, data.goalExpectedNow(g))} · arrivo stimato ${_date(context, data.goalEndDate(g))}',
                      'Expected today by the curve: ${_val(g, data.goalExpectedNow(g))} · estimated arrival ${_date(context, data.goalEndDate(g))}'),
              style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
          if (drift.abs() >= 1 && g.family == GoalFamily.result)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                  drift > 0
                      ? tr(context, 'Il tuo ritmo è più lento della stima: la roadmap si è allungata di ${drift.round()} giorni.',
                          'Your pace is slower than estimated: the roadmap got ${drift.round()} days longer.')
                      : tr(context, 'Il tuo ritmo è più veloce della stima: ${(-drift).round()} giorni in meno.',
                          'Your pace is faster than estimated: ${(-drift).round()} days fewer.'),
                  style: WayFonts.ui(size: 12, color: c.inkFaint)),
            ),
          const SizedBox(height: 14),
          if (g.family != GoalFamily.abstinence)
            _Card(
              child: SizedBox(
                height: 170,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: GoalChartPainter(
                    goal: g,
                    colors: c,
                    steps: steps,
                    observations: obs,
                    nowDay: data.goalActiveDay(g),
                  ),
                ),
              ),
            ),
          if (valueTask != null && valueTask.isRecord) ...[
            const SizedBox(height: 12),
            PrimaryButton(
              label: valueTask.boost == TaskBoost.event
                  ? tr(context, 'Registra evento', 'Log event')
                  : tr(context, 'Nuova rilevazione', 'New reading'),
              icon: Icons.edit_note_rounded,
              onPressed: () => _recordDialog(context, ref, g, valueTask),
            ),
            if (valueTask.boost == TaskBoost.reading)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    tr(context, 'Una volta a settimana, nel weekend. È un dato misurato, non un’autovalutazione.',
                        'Once a week, at the weekend. It is a measured figure, not a self-assessment.'),
                    style: WayFonts.ui(size: 12, color: c.inkFaint)),
              ),
          ],
          const SizedBox(height: 18),
          SectionLabel(tr(context, 'Passi', 'Steps')),
          for (final s in steps)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Icon(s.reached ? Icons.check_circle : Icons.radio_button_unchecked,
                    size: 18,
                    color: s.reached ? c.easy : (s == next ? c.accent : c.inkFaint)),
                const SizedBox(width: 10),
                Text(_val(g, s.value),
                    style: WayFonts.ui(
                        size: 14,
                        weight: s == next ? FontWeight.w700 : FontWeight.w500,
                        color: c.ink)),
                const Spacer(),
                Text(
                    s.reached
                        ? _date(context, Dates.parse(s.reachedOn!))
                        : _date(context, data.goalStepDate(g, s)),
                    style: WayFonts.mono(size: 11.5, color: c.inkFaint)),
              ]),
            ),
          const SizedBox(height: 14),
          SectionLabel(tr(context, 'Albero di task', 'Task tree')),
          _TreeView(goal: g),
          const SizedBox(height: 14),
          SectionLabel(tr(context, 'Efficienza delle task', 'Task efficiency')),
          _BenchmarkView(goal: g, bench: bench),
        ],
      ),
    );
  }
}

Future<void> _recordDialog(
    BuildContext context, WidgetRef ref, Goal g, Task t) async {
  final ctl = TextEditingController(
      text: t.boost == TaskBoost.event ? '1' : '');
  final v = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t.name),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(suffixText: g.unit),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(tr(context, 'Annulla', 'Cancel'))),
        TextButton(
            onPressed: () => Navigator.of(ctx)
                .pop(double.tryParse(ctl.text.replaceAll(',', '.').trim())),
            child: Text(tr(context, 'Salva', 'Save'))),
      ],
    ),
  );
  if (v == null || v <= 0) return;
  ref.read(appProvider.notifier).recordGoalValue(g, v);
}

class _TreeView extends ConsumerWidget {
  const _TreeView({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final lang = context.s.lang;
    final tree = habitPackById(goal.packId);
    final linked = goal.valueTaskId == null ? null : data.taskById(goal.valueTaskId!);
    if (tree == null) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (final s in tree.seeds) {
      Task? t;
      for (final x in data.tasks) {
        if (x.packId == goal.packId && x.packSeedKey == s.localKey && !x.archived) t = x;
      }
      if (t == null && s.localKey == tree.seeds.first.localKey && linked != null) {
        t = linked; // astinenza esistente collegata
      }
      final maxLv = s.upgrades.length;
      final health = t == null ? 0.0 : data.taskHealth(t);
      rows.add(Padding(
        padding: EdgeInsets.only(left: s.root ? 0 : 18, bottom: 8),
        child: GestureDetector(
          onTap: t == null ? null : () => showTaskDetailSheet(context, ref, t!),
          child: Opacity(
            opacity: t == null ? 0.4 : 1,
            child: Row(children: [
              Icon(
                  t == null
                      ? Icons.lock_outline
                      : (s.root ? Icons.circle : Icons.subdirectory_arrow_right_rounded),
                  size: t == null || !s.root ? 16 : 10,
                  color: t == null ? c.inkFaint : c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(t?.name ?? s.name(lang),
                    style: WayFonts.ui(size: 13.5, color: c.ink)),
              ),
              if (t != null) ...[
                Text(maxLv == 0 ? '' : 'LV${t.level}/$maxLv',
                    style: WayFonts.mono(size: 11.5, color: c.inkSoft)),
                const SizedBox(width: 8),
                Text('${(health * 100).round()}%',
                    style: WayFonts.mono(
                        size: 11.5,
                        color: health >= 0.95 ? c.easy : (health >= 0.6 ? c.media : c.hard))),
              ] else
                Text(tr(context, 'da sbloccare', 'locked'),
                    style: WayFonts.mono(size: 11, color: c.inkFaint)),
            ]),
          ),
        ),
      ));
    }
    return Column(children: rows);
  }
}

class _BenchmarkView extends ConsumerWidget {
  const _BenchmarkView({required this.goal, required this.bench});
  final Goal goal;
  final List<({Task task, String label, double? r})>? bench;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.c;
    final data = ref.watch(appProvider);
    if (goal.family != GoalFamily.result) {
      final w = data.goalWeakestTask(goal);
      return Text(
          w == null
              ? tr(context, 'Nessuna task arrugginita: l’albero è in salute.',
                  'No rusty task: the tree is healthy.')
              : tr(context, 'Il punto debole è “${w.name}”: è la task più arrugginita dell’albero.',
                  'The weak spot is “${w.name}”: the rustiest task of the tree.'),
          style: WayFonts.ui(size: 13, color: c.inkSoft));
    }
    if (bench == null) {
      return Text(
          tr(context,
              'Dati insufficienti: servono almeno ${GoalEngine.benchWeeks} settimane e 3 rilevazioni.',
              'Not enough data: at least ${GoalEngine.benchWeeks} weeks and 3 readings are needed.'),
          style: WayFonts.ui(size: 13, color: c.inkFaint));
    }
    if (bench!.isEmpty) {
      return Text(
          tr(context,
              'L’albero ha solo la task valore: i rami da confrontare arrivano con i level up.',
              'The tree only has the value task: branches to compare come with level ups.'),
          style: WayFonts.ui(size: 13, color: c.inkFaint));
    }
    String label(String l) => switch (l) {
          'driving' => tr(context, 'sembra trainante', 'seems to drive it'),
          'review' => tr(context, 'da rivedere: la fai ma l’obiettivo non si muove',
              'to review: you do it but the goal doesn’t move'),
          _ => tr(context, 'neutra', 'neutral'),
        };
    return Column(children: [
      for (final b in bench!)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Expanded(
                child: Text(b.task.name, style: WayFonts.ui(size: 13.5, color: c.ink))),
            Text(label(b.label),
                style: WayFonts.mono(
                    size: 11.5,
                    color: b.label == 'driving'
                        ? c.easy
                        : (b.label == 'review' ? c.hard : c.inkFaint))),
          ]),
        ),
      Text(
          tr(context, 'Nelle ultime settimane: è una correlazione, non una prova.',
              'Over the last weeks: it is a correlation, not proof.'),
          style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
    ]);
  }
}

/// Curva attesa, passi e valori osservati (spec 6). Asse x in giorni attivi.
class GoalChartPainter extends CustomPainter {
  GoalChartPainter({
    required this.goal,
    required this.colors,
    required this.steps,
    required this.observations,
    required this.nowDay,
  });

  final Goal goal;
  final dynamic colors;
  final List<GoalStep> steps;
  final List<({double t, double v})> observations;
  final double nowDay;

  @override
  void paint(Canvas canvas, Size size) {
    final g = goal;
    final maxT = math.max(g.horizonDays, nowDay) * 1.02;
    var lo = math.min(g.start, g.target), hi = math.max(g.start, g.target);
    for (final o in observations) {
      lo = math.min(lo, o.v);
      hi = math.max(hi, o.v);
    }
    if (hi == lo) hi = lo + 1;
    final pad = (hi - lo) * 0.08;
    lo -= pad;
    hi += pad;
    Offset p(double t, double v) => Offset(
        t / maxT * size.width, size.height - (v - lo) / (hi - lo) * size.height);
    final line = Paint()
      ..color = (colors.line as Color)
      ..strokeWidth = 1;
    canvas.drawLine(p(0, g.target), p(maxT, g.target), line);
    final curve = Path()..moveTo(p(0, g.start).dx, p(0, g.start).dy);
    for (var i = 1; i <= 80; i++) {
      final t = g.horizonDays * i / 80;
      final o = p(t, expectedValue(g, t));
      curve.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
        curve,
        Paint()
          ..color = (colors.inkFaint as Color)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    for (final s in steps.where((s) => !s.reached)) {
      canvas.drawCircle(p(s.atDay, s.value), 3.5,
          Paint()..color = (colors.accent as Color));
    }
    if (observations.isNotEmpty) {
      final obs = Path();
      for (var i = 0; i < observations.length; i++) {
        final o = p(observations[i].t, observations[i].v);
        if (i == 0) {
          obs.moveTo(o.dx, o.dy);
        } else {
          obs.lineTo(o.dx, o.dy);
        }
        canvas.drawCircle(o, 3, Paint()..color = (colors.easy as Color));
      }
      canvas.drawPath(
          obs,
          Paint()
            ..color = (colors.easy as Color)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
    }
    if (nowDay > 0) {
      final x = nowDay / maxT * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height),
          Paint()..color = (colors.accent as Color).withValues(alpha: 0.4));
    }
  }

  @override
  bool shouldRepaint(covariant GoalChartPainter old) => true;
}

// ---------------------------------------------------------------- badge (17)

String badgeLabel(BuildContext context, AppData data, String id) {
  final parts = id.split(':');
  String goalName(String gid) => data.goalById(gid)?.name ?? '';
  switch (parts.first) {
    case 'first_step':
      return tr(context, 'Primo passo · ${goalName(parts[1])}',
          'First step · ${goalName(parts[1])}');
    case 'step':
      return tr(context, 'Passo ${parts[2]} · ${goalName(parts[1])}',
          'Step ${parts[2]} · ${goalName(parts[1])}');
    case 'goal':
      return tr(context, 'Obiettivo raggiunto · ${goalName(parts[1])}',
          'Goal reached · ${goalName(parts[1])}');
    case 'clean':
      return tr(context, 'Pulito · ${goalName(parts[1])}',
          'Clean · ${goalName(parts[1])}');
    case 'branch':
      return tr(context, 'Ramo · ${data.taskById(parts[1])?.name ?? ''}',
          'Branch · ${data.taskById(parts[1])?.name ?? ''}');
    case 'record':
      return tr(context, 'Record settimanale', 'Weekly record');
    case 'comeback':
      return tr(context, 'Ritorno · ${goalName(parts[1])}',
          'Comeback · ${goalName(parts[1])}');
  }
  return id;
}

IconData badgeIcon(String id) => switch (id.split(':').first) {
      'first_step' => Icons.directions_walk_rounded,
      'step' => Icons.military_tech_outlined,
      'goal' => Icons.emoji_events_outlined,
      'clean' => Icons.spa_outlined,
      'branch' => Icons.park_outlined,
      'record' => Icons.bolt_rounded,
      'comeback' => Icons.replay_rounded,
      _ => Icons.star_outline,
    };

class BadgesSection extends ConsumerWidget {
  const BadgesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(appProvider);
    final c = context.c;
    final list = data.badges.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionLabel(tr(context, 'Badge', 'Badges')),
      if (list.isEmpty)
        Text(
            tr(context, 'Arrivano con i passi, i rami sbloccati e i record. Non danno punti e non si perdono.',
                'They come with steps, unlocked branches and records. They give no points and are never lost.'),
            style: WayFonts.ui(size: 12.5, color: c.inkFaint)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in list)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: c.surface2,
              border: Border.all(color: c.line),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(badgeIcon(e.key), size: 15, color: c.accent),
              const SizedBox(width: 6),
              Text(badgeLabel(context, data, e.key),
                  style: WayFonts.ui(size: 12, color: c.inkSoft)),
            ]),
          ),
      ]),
    ]);
  }
}
