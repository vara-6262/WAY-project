import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/goal_catalog.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/state/providers.dart';

// Test del sistema Obiettivi (docs/obiettivi.md).

Goal _goal({
  GoalCurve curve = GoalCurve.linear,
  double start = 0,
  double target = 10,
  double horizon = 90,
  ValueMode mode = ValueMode.maxOfTask,
  String? valueTaskId,
  DateTime? createdOn,
}) =>
    Goal(
      id: 'g',
      templateId: 'run',
      name: 'Test',
      family: GoalFamily.result,
      eval: GoalEval.milestone,
      curve: curve,
      valueMode: mode,
      start: start,
      target: target,
      unit: 'km',
      createdOn: createdOn ?? Dates.addDays(Dates.today(), -60),
      horizonDays: horizon,
      initialHorizonDays: horizon,
      valueTaskId: valueTaskId,
      granularity: 0.5,
    );

Task _task(String id,
        {TaskKind kind = TaskKind.complete,
        TaskBoost boost = TaskBoost.none,
        List<int> days = const [0, 1, 2, 3, 4, 5, 6],
        String? packId,
        String? triggerId,
        DateTime? createdOn}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: days,
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      start: 0,
      end: 23,
      boost: boost,
      packId: packId,
      triggerId: triggerId,
      createdOn: createdOn ?? Dates.addDays(Dates.today(), -60),
    );

AppData _data(List<Task> tasks,
        {Map<String, Map<String, double>> log = const {},
        Set<String> present = const {},
        List<Goal> goals = const [],
        List<AppPause> pauses = const []}) =>
    buildEmptyData().copyWith(
      tasks: tasks,
      coreIds: [for (final t in tasks) if (t.packId == null) t.id],
      log: log,
      presentDays: present,
      goals: goals,
      pauses: pauses,
    );

String _k(int daysAgo) => Dates.key(Dates.addDays(Dates.today(), -daysAgo));

void main() {
  group('curve (spec 6.2)', () {
    test('partono da 0, arrivano a 1 e sono monotone', () {
      for (final c in GoalCurve.values) {
        expect(curveFraction(c, 0), closeTo(c == GoalCurve.steps ? 0.25 : 0, 1e-9));
        expect(curveFraction(c, 1), closeTo(1, 1e-9));
        var prev = -1.0;
        for (var i = 0; i <= 20; i++) {
          final v = curveFraction(c, i / 20);
          expect(v, greaterThanOrEqualTo(prev - 1e-9));
          prev = v;
        }
      }
    });

    test('saturante davanti, accelerata dietro', () {
      expect(curveFraction(GoalCurve.saturating, 0.5), greaterThan(0.5));
      expect(curveFraction(GoalCurve.accelerating, 0.5), lessThan(0.5));
    });
  });

  group('passi (spec 6.3)', () {
    test('ogni passo dura al massimo un mese e l ultimo e l arrivo', () {
      final g = _goal(horizon: 200);
      final steps = roadmap(g);
      expect(steps.last.value, g.target);
      var prev = 0.0;
      for (final s in steps) {
        expect(s.atDay - prev, lessThanOrEqualTo(stepMaxDays + 1e-9));
        prev = s.atDay;
      }
    });

    test('se il ritmo rallenta i passi aumentano, quelli raggiunti restano', () {
      final g = _goal(horizon: 90).copyWith(
          reached: [const ReachedStep(value: 3.5, day: '2026-01-01')]);
      final slow = g.copyWith(horizonDays: 180);
      final a = roadmap(g), b = roadmap(slow);
      expect(b.length, greaterThan(a.length));
      expect(b.first.reached, isTrue);
      expect(b.first.value, 3.5);
      expect(b.where((s) => !s.reached).every((s) => s.value > 3.5), isTrue);
    });

    test('obiettivo in discesa (peso)', () {
      final g = _goal(start: 80, target: 75, horizon: 100);
      final steps = roadmap(g);
      expect(steps.first.value, lessThan(80));
      expect(steps.last.value, 75);
      expect(passes(g, 74.8, 75), isTrue);
    });
  });

  group('adattamento (spec 6.3, 6.4)', () {
    test('il fit ritrova la scala temporale', () {
      final g = _goal(horizon: 90);
      final truth = g.copyWith(horizonDays: 150);
      final obs = [
        for (final t in [10.0, 30.0, 50.0, 70.0])
          (t: t, v: expectedValue(truth, t)),
      ];
      expect(fitHorizon(g, obs), closeTo(150, 8));
    });

    test('servono 3 osservazioni su 3 settimane', () {
      final g = _goal();
      expect(fitHorizon(g, [(t: 1.0, v: 1.0), (t: 5.0, v: 2.0)]), isNull);
      expect(
          fitHorizon(g, [(t: 1.0, v: 1.0), (t: 5.0, v: 2.0), (t: 9.0, v: 3.0)]),
          isNull);
    });

    test('variazione massima del 30% per ricalcolo', () {
      expect(adaptHorizon(100, 1000), 130);
      expect(adaptHorizon(100, 10), 70);
      expect(adaptHorizon(100, 120), 110);
    });
  });

  group('pausa (spec 16)', () {
    test('un giorno in pausa e assente anche se l app era aperta', () {
      final d = _data([_task('a')],
          present: {_k(2)},
          pauses: [AppPause(from: _k(3), to: _k(1))]);
      expect(d.wasPresent(Dates.addDays(Dates.today(), -2)), isFalse);
    });

    test('tre giorni di assenza aprono una pausa retroattiva', () {
      final d = _data([_task('a')],
          present: {_k(5)}, log: {_k(5): {'a': 1}});
      final next = d.withInactivityDetected();
      expect(next.pauses.length, 1);
      expect(next.pauses.single.from, _k(4));
      expect(next.pauses.single.to, _k(1));
      // Idempotente.
      expect(next.withInactivityDetected().pauses.length, 1);
    });

    test('presenza vuota: aperta ma quasi niente registrato', () {
      final present = {for (var i = 1; i <= 7; i++) _k(i)};
      final d = _data([_task('a'), _task('b')], present: present);
      expect(d.withInactivityDetected().pauses.length, 1);
      final busy = _data([_task('a'), _task('b')],
          present: present,
          log: {for (var i = 1; i <= 7; i++) _k(i): {'a': 1, 'b': 1}});
      expect(busy.withInactivityDetected().pauses, isEmpty);
    });

    test('i giorni attivi dell obiettivo saltano la pausa', () {
      final g = _goal(createdOn: Dates.addDays(Dates.today(), -9));
      final d = _data([], goals: [g], pauses: [AppPause(from: _k(5), to: _k(3))]);
      expect(d.goalActiveDay(g), 7);
    });
  });

  group('task boostate (spec 9-10)', () {
    test('la rilevazione non entra nel denominatore ma da punti se fatta', () {
      final t = _task('w', kind: TaskKind.measure, boost: TaskBoost.reading,
          days: const []);
      final today = Dates.today();
      var d = _data([t]);
      expect(d.scheduledOn(t, today), isFalse);
      expect(d.taskDayExpected(t, today), 0);
      d = d.copyWith(log: {Dates.key(today): {'w': 78.5}});
      expect(d.taskPoints(t, today), d.sabusMult(t));
      expect(d.taskCounts(t, today), isTrue);
    });

    test('mantenimento a occasione: neutro senza occasione', () {
      final sig = _task('out', boost: TaskBoost.occasionSignal);
      final m = _task('drink',
          kind: TaskKind.maintenance, boost: TaskBoost.occasion, triggerId: 'out');
      final y = Dates.addDays(Dates.today(), -1);
      var d = _data([sig, m], present: {Dates.key(y)});
      expect(d.appliesOn(m, y), isFalse);
      expect(d.scheduledOn(m, y), isFalse);
      expect(d.scheduledOn(sig, y), isFalse);
      d = d.copyWith(log: {Dates.key(y): {'out': 1}});
      expect(d.appliesOn(m, y), isTrue);
      expect(d.taskCounts(m, y), isTrue);
    });
  });

  test('bonus di allineamento sulle task di un obiettivo attivo (spec 13)', () {
    final g = _goal();
    final t = _task('r', packId: g.packId);
    final free = _task('x');
    final d = _data([t, free], goals: [g]);
    final today = Dates.today();
    expect(d.alignmentOn(t), SabusScoring.alignmentK);
    expect(d.alignmentOn(free), 1);
    expect(d.taskDayExpected(t, today),
        closeTo(d.taskDayExpected(free, today) * SabusScoring.alignmentK, 1e-9));
  });

  group('valore e roadmap (spec 4-5)', () {
    test('traguardo: massimo della prestazione', () {
      final t = _task('run', kind: TaskKind.measure);
      final g = _goal(start: 2, valueTaskId: 'run');
      final d = _data([t], goals: [g], log: {
        _k(10): {'run': 3},
        _k(5): {'run': 5},
        _k(1): {'run': 4},
      });
      expect(d.goalValue(g), 5);
    });

    test('rilevazione: media dell ultima settimana', () {
      final t = _task('w', kind: TaskKind.measure, boost: TaskBoost.reading);
      final g = _goal(start: 80, target: 75, mode: ValueMode.reading, valueTaskId: 'w');
      final d = _data([t], goals: [g], log: {
        _k(20): {'w': 79},
        _k(3): {'w': 78},
        _k(1): {'w': 77},
      });
      expect(d.goalValue(g), 77.5);
    });

    test('eventi: si sommano dalla partenza', () {
      final t = _task('e', kind: TaskKind.measure, boost: TaskBoost.event);
      final g = _goal(mode: ValueMode.eventCount, valueTaskId: 'e', target: 5);
      final d = _data([t], goals: [g], log: {
        _k(30): {'e': 1},
        _k(2): {'e': 2},
      });
      expect(d.goalValue(g), 3);
    });

    test('i passi raggiunti si registrano con il badge', () {
      final t = _task('run', kind: TaskKind.measure);
      final g = _goal(start: 2, target: 10, horizon: 120, valueTaskId: 'run');
      final d = _data([t], goals: [g], log: {_k(1): {'run': 6}});
      final next = d.withGoalsRefreshed();
      final ng = next.goals.single;
      expect(ng.reached, isNotEmpty);
      expect(ng.reached.every((r) => r.value <= 6), isTrue);
      expect(next.badges.keys, contains('first_step:g'));
      // Idempotente.
      expect(next.withGoalsRefreshed().goals.single.reached.length,
          ng.reached.length);
    });
  });

  test('i dati degli obiettivi si serializzano', () {
    final g = _goal(valueTaskId: 'x').copyWith(
        reached: [const ReachedStep(value: 2, day: '2026-01-01')]);
    final d = _data([_task('x', boost: TaskBoost.reading)],
        goals: [g],
        pauses: [const AppPause(from: '2026-01-01', to: '2026-01-03')]).copyWith(
      badges: {'goal:g': '2026-02-01'},
      recapSeenWeek: '2026-01-05',
    );
    final back = AppData.fromJson(d.toJson());
    expect(back.goals.single.reached.single.value, 2);
    expect(back.goals.single.valueMode, ValueMode.maxOfTask);
    expect(back.pauses.single.to, '2026-01-03');
    expect(back.badges['goal:g'], '2026-02-01');
    expect(back.recapSeenWeek, '2026-01-05');
    expect(back.tasks.single.boost, TaskBoost.reading);
  });

  group('creazione e albero (spec 7)', () {
    Future<ProviderContainer> make() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(
            Bootstrap(mode: PrototypeMode.zero, data: buildEmptyData())),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('un obiettivo applica solo le radici', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.createGoal(goalTemplateById('tidy')!, start: 0, target: 1);
      final d = c.read(appProvider);
      final g = d.goals.single;
      expect(d.goalTasks(g).map((t) => t.packSeedKey), ['bed']);
      expect(d.tasksInScope().any((t) => t.packSeedKey == 'bed'), isTrue);
      expect(d.goalTreeFraction(g), lessThan(0.5));
    });

    test('il level up fa nascere il ramo come compagna', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.createGoal(goalTemplateById('tidy')!, start: 0, target: 1);
      var d = c.read(appProvider);
      final bed = d.goalTasks(d.goals.single).single;
      n.applyPackUpgrade(bed);
      d = c.read(appProvider);
      final clothes = d.tasks.firstWhere((t) => t.packSeedKey == 'clothes');
      expect(clothes.companionOf, bed.id);
      expect(clothes.companionLevel, 1);
      expect(d.badges.keys, contains('branch:${clothes.id}'));
    });

    test('il valore e la task boostata di rilevazione', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.createGoal(goalTemplateById('weight')!, start: 80, target: 75);
      var d = c.read(appProvider);
      final g = d.goals.single;
      expect(d.goalValueTask(g)!.boost, TaskBoost.reading);
      expect(g.horizonDays, greaterThanOrEqualTo(90)); // 5 kg a 1,5 kg/mese
      n.recordGoalValue(g, 76.5);
      d = c.read(appProvider);
      expect(d.goalValue(d.goals.single), 76.5);
      expect(d.goals.single.reached, isNotEmpty);
    });

    test('astinenza da obiettivo: arrivo a 3 tau', () async {
      final c = await make();
      c.read(appProvider.notifier).createGoal(goalTemplateById('quit')!,
          start: 0, target: 0, name: 'Smettere di fumare', tau: 14);
      final d = c.read(appProvider);
      final g = d.goals.single;
      expect(g.target, 42);
      expect(d.goalValueTask(g)!.kind, TaskKind.abstinence);
      expect(d.goalRoadmap(g).map((s) => s.value), [14, 28, 42]);
    });

    test('eliminare un obiettivo toglie il suo albero', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      final id = n.createGoal(goalTemplateById('run')!, start: 2, target: 10);
      n.removeGoal(id);
      final d = c.read(appProvider);
      expect(d.goals, isEmpty);
      expect(d.tasks, isEmpty);
    });
  });
}
