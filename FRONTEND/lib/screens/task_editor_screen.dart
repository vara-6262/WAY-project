import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/models/app_data.dart';
import 'package:way/screens/wizard_scaffold.dart';

import '../fx/fx_controller.dart';
import '../l10n/strings.dart';
import '../fx/reward.dart';
import '../data/glyphs.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../state/providers.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import '../widgets/domain_editor.dart';

/// Editor unico e compatto di una task (una sola schermata), riusato per
/// modifica / upgrade / riconfigurazione. Nome e icona stanno in cima e si
/// cambiano sempre; le condizioni (requisiti, orari, tipo) solo finche' la task
/// e' modificabile o al level up. Tipo e target sotto "Altre opzioni". Tutto
/// precompilato: se non tocchi nulla resta com'e'. La creazione resta nel wizard.
class TaskEditorScreen extends ConsumerStatefulWidget {
  const TaskEditorScreen({super.key, required this.taskId, required this.mode});

  final String taskId;
  final TaskEditMode mode; // edit | upgrade | reconfig

  @override
  ConsumerState<TaskEditorScreen> createState() => _TaskEditorScreenState();
}

class _TaskEditorScreenState extends ConsumerState<TaskEditorScreen> {
  late final TextEditingController _name;
  late String _iconKey;
  late final List<TextEditingController> _reqs;
  late final TextEditingController _target;
  late final Set<int> _days;
  late DomainPeriod _period;
  late int _start;
  late int _end;
  late TaskKind _kind;
  late RewardCurve _reward;
  late int _tau;
  late bool _codependent;
  String? _triggerId;
  String? _triggerAnchorKey;
  late int _windowMinutes;
  bool _downgrade = false;
  bool _advanced = false;
  bool _init = false;

  /// Suggerimento dei segnali per questo upgrade (solo in modalita' upgrade):
  /// l'editor parte gia' precompilato, l'utente conferma o cambia.
  UpgradeHint? _hint;

  static const _presetWindows = [30, 60, 120, 240, 0]; // 0 = libera (fino a sera)

  Task? get _task {
    for (final t in ref.read(appProvider).tasks) {
      if (t.id == widget.taskId) return t;
    }
    return null;
  }

  void _initFrom(Task t) {
    _name = TextEditingController(text: t.name);
    _iconKey = t.iconKey;
    _reqs = [for (final c in t.criteria) TextEditingController(text: c.text)];
    if (_reqs.isEmpty) _reqs.add(TextEditingController());
    _target = TextEditingController(
        text: t.target % 1 == 0 ? t.target.toStringAsFixed(0) : '${t.target}');
    _days = {...t.days};
    _period = t.period;
    _start = t.start;
    _end = t.end;
    _kind = t.kind;
    _reward = t.reward;
    _tau = t.tau;
    _codependent = t.triggerId != null;
    _triggerId = t.triggerId;
    _triggerAnchorKey = t.triggerAnchorKey;
    _windowMinutes = t.windowMinutes;
    if (widget.mode == TaskEditMode.upgrade) _applyHint(t);
    _init = true;
  }

  void _applyHint(Task t) {
    _hint = ref.read(appProvider).upgradeHint(t);
    switch (_hint) {
      case UpgradeHint.raiseTarget:
        // +20%, almeno +1 sui target interi.
        final raised = t.target % 1 == 0
            ? (t.target * 1.2).round().clamp(t.target.toInt() + 1, 1 << 30)
                .toDouble()
            : double.parse((t.target * 1.2).toStringAsFixed(1));
        _target.text = raised % 1 == 0
            ? raised.toStringAsFixed(0)
            : raised.toStringAsFixed(1);
        _advanced = true; // il target sta sotto "Altre opzioni"
      case UpgradeHint.narrowWindow:
        // Prossima finestra piu' stretta tra i preset (libera -> 4 ore).
        if (_windowMinutes <= 0) {
          _windowMinutes = 240;
        } else {
          final smaller = [for (final w in _presetWindows) if (w > 0 && w < _windowMinutes) w];
          if (smaller.isNotEmpty) _windowMinutes = smaller.last;
        }
      case UpgradeHint.harderCriteria:
        _reqs.add(TextEditingController()); // campo pronto per il nuovo requisito
      case null:
        break;
    }
  }

  String? _hintText(BuildContext context) => switch (_hint) {
        UpgradeHint.raiseTarget => context.s.hintRaiseTarget,
        UpgradeHint.narrowWindow => context.s.hintNarrowWindow,
        UpgradeHint.harderCriteria => context.s.hintHarderCriteria,
        null => null,
      };

  @override
  void dispose() {
    if (_init) {
      for (final c in _reqs) {
        c.dispose();
      }
      _target.dispose();
      _name.dispose();
    }
    super.dispose();
  }

  List<String> get _reqTexts =>
      _reqs.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList();

  double? get _targetVal => double.tryParse(_target.text.replaceAll(',', '.'));

  bool get _canCodep =>
      _kind == TaskKind.complete || _kind == TaskKind.measure;
  bool get _isAbst => _kind == TaskKind.abstinence;
  bool get _isCodep =>
      _canCodep && (_codependent || _triggerAnchorKey != null);

  /// In modifica semplice, fuori dalla finestra di edit (o per le task di un
  /// pack) le condizioni restano ferme: si cambiano solo nome e icona.
  bool _locked(Task t) =>
      widget.mode == TaskEditMode.edit && !(t.editable && !t.isPackTask);

  String _label(BuildContext context) => switch (widget.mode) {
        TaskEditMode.upgrade => 'LEVEL UP',
        TaskEditMode.reconfig => 'RICONFIGURA',
        _ => 'MODIFICA',
      };

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final t = _task;
    if (t == null) {
      return const Scaffold(body: SafeArea(child: SizedBox.shrink()));
    }
    if (!_init) _initFrom(t);

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_label(context),
                          style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                      const SizedBox(height: 2),
                      Text(t.name,
                          style: WayFonts.display(size: 21, color: c.ink)),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).maybePop(),
                  child: Text(context.s.close,
                      style: WayFonts.ui(
                          size: 12,
                          weight: FontWeight.w700,
                          color: c.inkFaint)),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                children: [
                  // ---- NOME E ICONA (sempre modificabili) ----
                  LabeledField(
                      label: context.s.name,
                      controller: _name,
                      hint: context.s.nameHint),
                  const SizedBox(height: 12),
                  IconPicker(
                    icons: taskIcons,
                    selected: _iconKey,
                    onSelect: (k) => setState(() => _iconKey = k),
                  ),
                  const SizedBox(height: 18),
                  if (_locked(t)) ...[
                    Text(context.s.conditionsLocked,
                        style: WayFonts.ui(size: 12.5, color: c.inkSoft)),
                    if (t.period == DomainPeriod.weekly) ...[
                      const SizedBox(height: 12),
                      GhostButton(
                        label: context.s.convertToDaily,
                        onPressed: () {
                          ref.read(appProvider.notifier).convertToDaily(t);
                          showToast(context, context.s.convertToDaily);
                        },
                      ),
                    ],
                  ] else ...[
                  if (_hintText(context) != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.easyTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(children: [
                        Icon(Icons.trending_up, size: 16, color: c.easy),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_hintText(context)!,
                              style: WayFonts.ui(size: 12.5, color: c.ink)),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                  ],
                  // ---- REQUISITI ----
                  Text('REQUISITI',
                      style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _reqs.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        Expanded(
                          child: LabeledField(
                            label: context.s.requirementN(i + 1),
                            controller: _reqs[i],
                            hint: context.s.conditionHint,
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => setState(() {
                            if (_reqs.length > 1) _reqs.removeAt(i);
                          }),
                          child: Icon(Icons.close, size: 18, color: c.inkFaint),
                        ),
                      ]),
                    ),
                  GestureDetector(
                    onTap: () =>
                        setState(() => _reqs.add(TextEditingController())),
                    child: Text('+ aggiungi requisito',
                        style: WayFonts.ui(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: c.accent)),
                  ),

                  // ---- TIMEFRAME ----
                  if (!_isAbst) ...[
                    const SizedBox(height: 18),
                    Text('QUANDO',
                        style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                    const SizedBox(height: 8),
                    if (_canCodep) _modeToggle(c),
                    const SizedBox(height: 10),
                    if (_isCodep) _codepEditor(c, t) else _fixedEditor(),
                  ],

                  // ---- ALTRE OPZIONI ----
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () => setState(() => _advanced = !_advanced),
                    child: Row(children: [
                      Icon(_advanced ? Icons.expand_less : Icons.expand_more,
                          size: 18, color: c.inkFaint),
                      const SizedBox(width: 4),
                      Text('Altre opzioni',
                          style: WayFonts.ui(
                              size: 12.5,
                              weight: FontWeight.w700,
                              color: c.inkFaint)),
                    ]),
                  ),
                  if (_advanced) ...[
                    const SizedBox(height: 12),
                    Text('TIPO',
                        style: WayFonts.label(color: c.inkFaint, size: 9.5)),
                    const SizedBox(height: 8),
                    _kindChips(c),
                    if (_kind == TaskKind.measure) ...[
                      const SizedBox(height: 14),
                      LabeledField(
                        label: context.s.dailyTarget,
                        controller: _target,
                        hint: 'es. 3',
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                      ),
                    ],
                  ],

                  // ---- EXTRA DI CONTESTO ----
                  if (widget.mode == TaskEditMode.reconfig && t.level > 0) ...[
                    const SizedBox(height: 14),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.s.levelDown,
                          style: WayFonts.ui(size: 13.5, color: c.ink)),
                      value: _downgrade,
                      onChanged: (v) => setState(() => _downgrade = v),
                    ),
                    if (_downgrade)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: Text(
                          t.levelHistory.isEmpty
                              ? context.s.levelDownNoHistory
                              : context.s.levelDownRestoreNote,
                          style: WayFonts.mono(size: 10.5, color: c.inkFaint),
                        ),
                      ),
                  ],
                  ],
                ],
              ),
            ),

            // ---- BARRA SALVA ----
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.lineSoft)),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PrimaryButton(label: _saveLabel(context), onPressed: _save),
                if (widget.mode == TaskEditMode.upgrade) ...[
                  const SizedBox(height: 10),
                  GhostButton(
                    label: context.s.consolidate,
                    onPressed: () {
                      ref.read(appProvider.notifier).consolidateTask(t);
                      Navigator.of(context).maybePop();
                    },
                  ),
                ],
              ]),
            ),
          ],
        ),
      ),
    );
  }

  String _saveLabel(BuildContext context) => switch (widget.mode) {
        TaskEditMode.upgrade => context.s.levelUpAction,
        TaskEditMode.reconfig =>
          _downgrade ? context.s.levelDownAction : context.s.confirm,
        _ => context.s.save,
      };

  // ---- Sotto-editor ------------------------------------------------------

  Widget _modeToggle(dynamic c) {
    Widget opt(String label, bool sel, VoidCallback onTap) => Expanded(
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: sel ? c.accentTint : c.surface2,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: sel ? c.accent : c.line),
              ),
              child: Text(label,
                  style: WayFonts.ui(
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: sel ? c.accent : c.inkSoft)),
            ),
          ),
        );
    return Row(children: [
      opt('Fissa', !_codependent, () => setState(() => _codependent = false)),
      opt('Codipendente', _codependent,
          () => setState(() => _codependent = true)),
    ]);
  }

  Widget _fixedEditor() => DomainEditor(
        days: _days.toList()..sort(),
        period: _period,
        start: _start,
        end: _end,
        onToggleDay: (i) => setState(
            () => _days.contains(i) ? _days.remove(i) : _days.add(i)),
        onPeriod: (p) => setState(() => _period = p),
        onStart: (h) => setState(() => _start = h),
        onEnd: (h) => setState(() => _end = h),
      );

  Widget _codepEditor(dynamic c, Task self) {
    final data = ref.watch(appProvider);
    final isAnchor = _triggerAnchorKey != null;
    final triggers = isAnchor
        ? <Task>[]
        : data.tasks
            .where((t) =>
                t.id != self.id &&
                t.triggerId != self.id &&
                (t.kind == TaskKind.complete || t.kind == TaskKind.measure))
            .toList();
    final Task? trig = isAnchor
        ? data.taskById(data.resolveTriggerId(self) ?? '')
        : (triggers.isEmpty
            ? null
            : triggers.firstWhere((t) => t.id == _triggerId,
                orElse: () => triggers.first));
    if (!isAnchor && trig != null && _triggerId != trig.id) _triggerId = trig.id;
    if (!isAnchor && triggers.isEmpty) {
      return ExplainBox(context.s.codepNoTriggers);
    }

    Widget pill(String label, bool sel, VoidCallback onTap) => GestureDetector(
          onTap: onTap,
          child: Container(
            margin: const EdgeInsets.only(right: 6, bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: sel ? c.accentTint : c.surface2,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: sel ? c.accent : c.line),
            ),
            child: Text(label,
                style: WayFonts.ui(
                    size: 12,
                    weight: FontWeight.w700,
                    color: sel ? c.accent : c.inkSoft)),
          ),
        );

    final allowed = trig?.days ?? const [0, 1, 2, 3, 4, 5, 6];
    const dayNames = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isAnchor) ...[
          Text(context.s.codepTrigger,
              style: WayFonts.label(color: c.inkFaint, size: 9)),
          const SizedBox(height: 6),
          Wrap(
            children: [
              for (final tr in triggers)
                pill(tr.name, _triggerId == tr.id, () {
                  setState(() {
                    _triggerId = tr.id;
                    _days.removeWhere((d) => !tr.days.contains(d));
                    if (_days.isEmpty) _days.addAll(tr.days);
                  });
                }),
            ],
          ),
          const SizedBox(height: 10),
        ],
        Text(context.s.codepWindow,
            style: WayFonts.label(color: c.inkFaint, size: 9)),
        const SizedBox(height: 6),
        Wrap(children: [
          for (final w in _presetWindows)
            pill(w == 0 ? 'Libera' : (w < 60 ? '${w}m' : '${w ~/ 60}h'),
                _windowMinutes == w, () => setState(() => _windowMinutes = w)),
        ]),
        const SizedBox(height: 10),
        Text('GIORNI', style: WayFonts.label(color: c.inkFaint, size: 9)),
        const SizedBox(height: 6),
        Row(children: [
          for (var i = 0; i < 7; i++)
            if (allowed.contains(i))
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() =>
                      _days.contains(i) ? _days.remove(i) : _days.add(i)),
                  child: Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _days.contains(i) ? c.accentTint : c.surface2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: _days.contains(i) ? c.accent : c.line),
                    ),
                    child: Text(dayNames[i],
                        style: WayFonts.ui(
                            size: 11,
                            weight: FontWeight.w700,
                            color: _days.contains(i) ? c.accent : c.inkFaint)),
                  ),
                ),
              )
            else
              const Expanded(child: SizedBox.shrink()),
        ]),
      ],
    );
  }

  Widget _kindChips(dynamic c) {
    Widget chip(String label, TaskKind k) {
      final sel = _kind == k;
      return GestureDetector(
        onTap: () => setState(() {
          _kind = k;
          if (!_canCodep) _codependent = false; // mant/astinenza non codip.
        }),
        child: Container(
          margin: const EdgeInsets.only(right: 6, bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: sel ? c.accentTint : c.surface2,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c.accent : c.line),
          ),
          child: Text(label,
              style: WayFonts.ui(
                  size: 12,
                  weight: FontWeight.w700,
                  color: sel ? c.accent : c.inkSoft)),
        ),
      );
    }

    return Wrap(children: [
      chip(context.s.kindComplete, TaskKind.complete),
      chip(context.s.kindMeasure, TaskKind.measure),
      chip(context.s.kindMaintain, TaskKind.maintenance),
      chip(context.s.kindAbstinence, TaskKind.abstinence),
    ]);
  }

  // ---- Salvataggio -------------------------------------------------------

  void _save() {
    final t = _task;
    if (t == null) return;
    final notifier = ref.read(appProvider.notifier);
    final name = _name.text.trim().isEmpty ? t.name : _name.text.trim();
    // Nome e icona vanno applicati alla versione aggiornata della task
    // (dopo upgrade/riconfigurazione), mai a una copia vecchia.
    void rename() {
      final cur = _task;
      if (cur != null && (name != cur.name || _iconKey != cur.iconKey)) {
        notifier.renameTask(cur, name: name, iconKey: _iconKey);
      }
    }

    if (_locked(t)) {
      rename();
      Navigator.of(context).maybePop();
      return;
    }
    final codep = _isCodep && (_triggerId != null || _triggerAnchorKey != null);
    final reqs = _reqTexts;
    final days = _isAbst
        ? const [0, 1, 2, 3, 4, 5, 6]
        : (_days.toList()..sort());
    final target = _kind == TaskKind.measure ? _targetVal : null;
    final trig = codep ? _triggerId : null;

    switch (widget.mode) {
      case TaskEditMode.upgrade:
        final from = t.level;
        notifier.applyUpgrade(
          t,
          requirements: reqs,
          kind: _kind,
          target: target,
          reward: _reward,
          tau: _tau,
          days: days,
          start: _start,
          end: _end,
          period: _period,
          triggerId: trig,
          windowMinutes: _windowMinutes,
        );
        final updated = ref
            .read(appProvider)
            .tasks
            .firstWhere((x) => x.id == t.id, orElse: () => t);
        final size = MediaQuery.of(context).size;
        Reward.levelUp(ref.read(fxProvider), updated, from,
            Offset(size.width / 2, size.height / 2));
        break;
      case TaskEditMode.reconfig:
        if (_downgrade) {
          notifier.levelDown(t);
        } else {
          notifier.applyReconfig(
            t,
            requirements: reqs,
            kind: _kind,
            target: target,
            reward: _reward,
            tau: _tau,
            days: days,
            start: _start,
            end: _end,
            period: _period,
            triggerId: trig,
            windowMinutes: _windowMinutes,
          );
        }
        break;
      case TaskEditMode.edit:
      case TaskEditMode.create:
        notifier.applyTaskEdit(
          t,
          name: name,
          iconKey: _iconKey,
          requirements: reqs,
          kind: _kind,
          target: target,
          reward: _reward,
          tau: _tau,
          days: days,
          start: _start,
          end: _end,
          period: _period,
          triggerId: trig,
          windowMinutes: _windowMinutes,
        );
        break;
    }
    rename();
    Navigator.of(context).maybePop();
  }
}
