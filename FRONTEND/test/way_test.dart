import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/packs.dart';
import 'package:way/state/providers.dart';
import 'package:way/screens/home_screen.dart' show fmtLeft;
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/data/icon_keywords.dart';

void main() {
  test('la difficolta segue il livello', () {
    expect(difficultyForLevel(0), Difficulty.easy);
    expect(difficultyForLevel(1), Difficulty.easy);
    expect(difficultyForLevel(2), Difficulty.media);
    expect(difficultyForLevel(4), Difficulty.media);
    expect(difficultyForLevel(5), Difficulty.hard);
  });

  test('la demo si serializza e torna identica', () {
    final seed = buildProxyData();
    final back = AppData.fromJson(seed.toJson());
    expect(back.tasks.length, seed.tasks.length);
    expect(back.places.length, seed.places.length);
    expect(back.coreIds, seed.coreIds);
    expect(back.activePlaceId, seed.activePlaceId);
    expect(back.onboarding.stage, OnboardingStage.done);
  });

  test('l archivio vuoto parte dall onboarding di benvenuto', () {
    final empty = buildEmptyData();
    expect(empty.tasks, isEmpty);
    expect(empty.onboarding.stage, OnboardingStage.welcome);
    expect(empty.onboarding.active, isTrue);
  });

  test('senza ambiente attivo resta solo la core session', () {
    final seed = buildProxyData().copyWith(clearActivePlace: true);
    final ids = seed.tasksInScope().map((t) => t.id).toSet();
    expect(ids, seed.coreIds.toSet());
  });

  test('la percentuale del giorno puo superare il 100', () {
    var seed = buildProxyData();
    final task = seed.tasks.firstWhere((t) => t.kind == TaskKind.measure);
    final today = Dates.today();
    final log = {for (final e in seed.log.entries) e.key: {...e.value}};
    log[Dates.key(today)] = {task.id: task.target * 2};
    seed = seed.copyWith(log: log);
    expect(seed.percentOf(task, today), greaterThan(100));
  });

  test('i giorni senza task non spezzano la serie', () {
    final empty = buildEmptyData();
    expect(empty.dayPercentSabus(Dates.today()), isNull);
    expect(empty.dayWinStreak(), 0);
  });

  test('l icona viene indovinata dal nome', () {
    expect(guessIcon('Allenamento'), 'gym');
    expect(guessIcon('Studio di storia'), 'study');
    expect(guessIcon('Sveglia 8:00'), 'alarm');
    expect(guessIcon('qualcosa di strano'), 'check');
  });

  test('la barra verso l upgrade usa la stessa soglia della Home', () {
    final seed = buildProxyData();
    for (final t in seed.tasks) {
      final p = seed.upgradeProgress(t);
      expect(p, inInclusiveRange(0.0, 1.0));
      if (seed.upgradeReady(t)) expect(p, 1.0);
    }
  });

  test('una nuova task parte con la barra vuota', () {
    final seed = buildProxyData();
    final t = seed.tasks.first.copyWith(
        createdOn: Dates.today(), streakSince: Dates.today());
    final d = seed.copyWith(tasks: [t, ...seed.tasks.skip(1)]);
    expect(d.upgradeProgress(t), lessThan(1.0));
  });

  test('esponenziale: se il valore raddoppia l accelerazione si dimezza', () {
    final seed = buildProxyData();
    final t = seed.tasks
        .firstWhere((x) => x.kind == TaskKind.measure)
        .copyWith(reward: RewardCurve.exponential);
    // Livello 0: p^2, all'80% del target il 64% del pieno.
    final r0 = numberCurvePoint(t, 0.8, 0) / numberCurvePoint(t, 1, 0);
    expect(r0, closeTo(0.64, 1e-9));
    // Salendo di livello non diventa piu' punitiva: la curva si ammorbidisce.
    final r5 = numberCurvePoint(t, 0.8, 5) / numberCurvePoint(t, 1, 5);
    expect(r5, greaterThan(r0));
    // L'extra di pendenza al target (oltre la lineare) resta lo stesso.
    double extraSlope(int lv) {
      const h = 1e-6;
      final full = numberCurvePoint(t, 1, lv);
      final slope = (full - numberCurvePoint(t, 1 - h, lv)) / h;
      return slope - full; // la lineare ha pendenza pari al valore pieno
    }
    expect(extraSlope(5), closeTo(extraSlope(0), 1e-3));
  });

  test('la soglia di upgrade e la base (niente sconti nascosti)', () {
    final seed = buildProxyData();
    for (final t in seed.tasks) {
      if (t.level < t.peakLevel) {
        expect(seed.upgradeThreshold(t), SabusScoring.upgradeFloor);
      } else {
        expect(seed.upgradeThreshold(t), seed.upgradeBase(t));
      }
    }
  });

  test('una task arrugginita pesa di piu nei punti attesi', () {
    final seed = buildProxyData();
    final t0 = seed.tasks.first.copyWith(rust: 0);
    final t1 = t0.copyWith(rust: 0.5);
    final y = Dates.addDays(Dates.today(), -1);
    expect(seed.rustWeightOn(t0, y), 1.0);
    expect(seed.rustWeightOn(t1, y), closeTo(1.5, 1e-9));
  });

  test('il bonus effettivo non supera il bonus pieno', () {
    final seed = buildProxyData();
    final today = Dates.today();
    final full = seed.dayBonusFraction(today);
    expect(seed.dayBonusEffective(today), lessThanOrEqualTo(full + 1e-9));
    expect(seed.dayBonusEffective(today) + seed.dayBonusPaused(today),
        closeTo(full, 1e-9));
  });

  test('la pausa del bonus e graduale: media della ruggine, non prodotto', () {
    final seed = buildProxyData();
    final scope = seed.tasksInScope().where((t) => !t.archived).toList();
    // Una sola task al massimo della ruggine, le altre sane.
    final rusty = {scope.first.id};
    final tasks = [
      for (final t in seed.tasks)
        t.copyWith(rust: rusty.contains(t.id) ? 1.0 : 0.0)
    ];
    final d = seed.copyWith(tasks: tasks);
    final r = d.environmentRust();
    expect(r, greaterThan(0.0));
    expect(r, lessThan(0.5)); // una task su molte non azzera il bonus
  });

  test('sopra il target l extra satura verso +30%', () {
    final seed = buildProxyData();
    final task = seed.tasks.firstWhere((t) => t.kind == TaskKind.measure);
    final at = seed.pointsAtValue(task, task.target);
    // Fuori dalla giornata completa l'anteprima non mostra extra.
    double pts(double v) {
      final today = Dates.today();
      final log = {for (final e in seed.log.entries) e.key: {...e.value}};
      log[Dates.key(today)] = {task.id: v};
      return seed.copyWith(log: log).taskPoints(task, today);
    }
    expect(pts(task.target * 2), greaterThan(at));
    expect(pts(task.target * 10), lessThanOrEqualTo(at * 1.3 + 1e-9));
  });

  test('l extra sopra target conta solo a giornata completa', () {
    final seed = buildProxyData();
    final today = Dates.today();
    final scheduled = seed
        .tasksInScope()
        .where((t) => seed.taskDayExpected(t, today) > 0)
        .toList();
    final measure = scheduled.firstWhere((t) => t.kind == TaskKind.measure);
    final log = {for (final e in seed.log.entries) e.key: {...e.value}};
    log[Dates.key(today)] = {measure.id: measure.target * 5};
    final partial = seed.copyWith(log: log);
    expect(partial.dayComplete(today), isFalse);
    expect(partial.dayPoints(today),
        lessThan(partial.expectedPointsFor(today)));
  });

  test('la ruggine scende subito quando il completamento chiude la serie', () {
    var seed = buildProxyData();
    final today = Dates.today();
    final y = Dates.addDays(today, -1);
    final task = seed.tasks.firstWhere((t) =>
        t.kind == TaskKind.complete &&
        t.triggerId == null &&
        t.period == DomainPeriod.daily &&
        seed.tasksInScope().any((x) => x.id == t.id));
    final everyDay = task.copyWith(days: const [0, 1, 2, 3, 4, 5, 6], rust: 0.5);
    final log = {for (final e in seed.log.entries) e.key: {...e.value}};
    log[Dates.key(y)] = {...?log[Dates.key(y)], task.id: 1};
    log[Dates.key(today)] = {...?log[Dates.key(today)], task.id: 0};
    seed = seed.copyWith(
      tasks: [for (final t in seed.tasks) t.id == task.id ? everyDay : t],
      log: log,
    );
    expect(seed.derivedRust(everyDay), closeTo(0.5, 1e-9));
    final done = {for (final e in log.entries) e.key: {...e.value}};
    done[Dates.key(today)]![task.id] = 1;
    final after = seed.copyWith(log: done);
    expect(after.derivedRust(everyDay),
        closeTo(0.5 - SabusScoring.rustRepairK, 1e-9));
  });

  test('il timer della finestra e compatto', () {
    expect(fmtLeft(21), '21m');
    expect(fmtLeft(60), '1h');
    expect(fmtLeft(65), '1h 05m');
  });

  group('ancore condivise risolte all applicazione del pack', () {
    Future<ProviderContainer> make() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [
        prefsProvider.overrideWithValue(prefs),
        bootstrapProvider.overrideWithValue(Bootstrap(
            mode: PrototypeMode.zero, data: buildEmptyData())),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    Task bySeed(AppData d, String pack, String key) =>
        d.tasks.firstWhere((t) => t.packId == pack && t.packSeedKey == key);

    test('il secondo pack aggancia l ancora del primo, senza doppioni',
        () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('circadian')!);
      n.applyPack(habitPackById('morning')!);
      final d = c.read(appProvider);
      final wake = bySeed(d, 'circadian', 'wake');
      expect(bySeed(d, 'morning', 'shower').triggerId, wake.id);
      expect(d.tasks.where((t) => t.anchorKey == 'wake').length, 1);
    });

    test('l ancora che arriva dopo collega chi la aspettava', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('morning')!);
      var shower = bySeed(c.read(appProvider), 'morning', 'shower');
      expect(shower.triggerId, isNull);
      expect(shower.triggerAnchorKey, 'wake');
      n.applyPack(habitPackById('circadian')!);
      final d = c.read(appProvider);
      shower = bySeed(d, 'morning', 'shower');
      expect(shower.triggerId, bySeed(d, 'circadian', 'wake').id);
      expect(shower.triggerAnchorKey, isNull);
    });

    test('togliendo il pack, l ancora usata da un altro pack resta', () async {
      final c = await make();
      final n = c.read(appProvider.notifier);
      n.applyPack(habitPackById('circadian')!);
      n.applyPack(habitPackById('morning')!);
      final wakeId = bySeed(c.read(appProvider), 'circadian', 'wake').id;
      n.removePack('circadian');
      final d = c.read(appProvider);
      expect(d.taskById(wakeId)?.packId, 'morning');
      expect(d.tasksInScope().any((t) => t.id == wakeId), isTrue);
    });

    test('i salvataggi vecchi tengono la primaria scelta', () {
      final d = buildEmptyData();
      final j = d.toJson();
      Map<String, dynamic> task(String id, {String? anchor, String? trig}) =>
          Task(
            id: id,
            name: id,
            iconKey: 'check',
            description: '',
            days: const [0, 1, 2, 3, 4, 5, 6],
            criteria: const [],
            kind: TaskKind.complete,
            reward: RewardCurve.linear,
            target: 1,
            start: 0,
            end: 23,
            period: DomainPeriod.daily,
            tau: 14,
            packId: 'p',
            level: 0,
            anchorKey: anchor,
            triggerAnchorKey: trig,
          ).toJson();
      j['tasks'] = [
        task('a', anchor: 'wake'),
        task('b', anchor: 'wake'),
        task('dep', trig: 'wake'),
      ];
      j['anchorPrimary'] = {'wake': 'b'};
      final back = AppData.fromJson(j);
      expect(back.tasks.map((t) => t.id), ['b', 'dep']);
      expect(back.taskById('dep')!.triggerId, 'b');
    });
  });
}
