import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/models/sabus_scoring.dart';
import 'package:way/screens/first_run_wizard.dart';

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
}
