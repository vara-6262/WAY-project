import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/models.dart';
import 'package:way/premium/limits.dart';
import 'package:way/premium/premium_config.dart';

Task _task(String id, {TaskKind kind = TaskKind.complete, String? packId}) =>
    Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: kind,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      packId: packId,
    );

Place _place(String id, int tasks) => Place(
      id: id,
      name: id,
      glyphKey: 'pin',
      description: '',
      useCore: true,
      taskIds: [for (var i = 0; i < tasks; i++) '$id-t$i'],
    );

void main() {
  final empty = buildEmptyData();

  test('premium non ha limiti', () {
    final full = empty.copyWith(
      places: [for (var i = 0; i < 20; i++) _place('p$i', 20)],
    );
    expect(Limits.addPlace(full, premium: true), isNull);
    expect(Limits.addToPlace(full.places.first, premium: true), isNull);
    expect(Limits.addToCore(full, premium: true), isNull);
    expect(Limits.addAbstinence(full, premium: true), isNull);
  });

  test('ambienti: si blocca al limite del piano gratuito', () {
    final max = FreeLimits.places!;
    final under = empty.copyWith(
        places: [for (var i = 0; i < max - 1; i++) _place('p$i', 0)]);
    final at = empty.copyWith(
        places: [for (var i = 0; i < max; i++) _place('p$i', 0)]);
    expect(Limits.addPlace(under, premium: false), isNull);
    expect(Limits.addPlace(at, premium: false), PaywallReason.places);
  });

  test('task per ambiente: conta anche il trigger trascinato', () {
    final max = FreeLimits.tasksPerPlace!;
    expect(Limits.addToPlace(_place('a', max - 1), premium: false), isNull);
    expect(Limits.addToPlace(_place('a', max - 1), premium: false, adding: 2),
        PaywallReason.tasksPerPlace);
    expect(Limits.addToPlace(_place('a', max), premium: false),
        PaywallReason.tasksPerPlace);
  });

  test('selezione nel wizard: chi era gia oltre puo solo scendere', () {
    final max = FreeLimits.tasksPerPlace!;
    expect(Limits.placeSelection(max, premium: false), isNull);
    expect(Limits.placeSelection(max + 1, premium: false),
        PaywallReason.tasksPerPlace);
    // ambiente importato con 9 task: puo' toglierne, non aggiungerne
    expect(Limits.placeSelection(8, premium: false, before: 9), isNull);
    expect(Limits.placeSelection(10, premium: false, before: 9),
        PaywallReason.tasksPerPlace);
  });

  test('astinenze: quelle dei pacchetti non contano', () {
    final max = FreeLimits.abstinences!;
    final d = empty.copyWith(tasks: [
      for (var i = 0; i < max; i++) _task('a$i', kind: TaskKind.abstinence),
      _task('pack', kind: TaskKind.abstinence, packId: 'quit'),
    ]);
    expect(Limits.abstinenceCount(d), max);
    expect(Limits.addAbstinence(d, premium: false), PaywallReason.abstinences);
    // modificare una delle proprie astinenze non conta contro se stessa
    expect(
        Limits.addAbstinence(d, premium: false, exceptTaskId: 'a0'), isNull);
  });

  test('core session: stesso tetto degli ambienti', () {
    final max = FreeLimits.coreTasks!;
    final d = empty.copyWith(coreIds: [for (var i = 0; i < max; i++) 'c$i']);
    expect(Limits.addToCore(d, premium: false), PaywallReason.coreTasks);
  });
}
