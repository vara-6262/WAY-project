import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/goals.dart';
import 'package:way/models/wrapped.dart';
import 'package:way/screens/wrapped_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

/// Il mese chiuso piu' recente.
WrappedPeriod lastMonth() {
  final t = Dates.today();
  return t.month == 1
      ? WrappedPeriod.month(t.year - 1, 12)
      : WrappedPeriod.month(t.year, t.month - 1);
}

/// Dati demo arricchiti: orari di chiusura, level up nel mese, un badge.
AppData richData() {
  var d = buildProxyData().copyWith(onboarding: OnboardingState.finished);
  final r = math.Random(3);
  final doneAt = <String, Map<String, int>>{};
  for (final e in d.log.entries) {
    doneAt[e.key] = {
      for (final id in e.value.keys)
        if ((e.value[id] ?? 0) > 0)
          id: r.nextDouble() < 0.7
              ? 6 * 60 + 30 + r.nextInt(200)
              : 12 * 60 + r.nextInt(600),
    };
  }
  final p = lastMonth();
  final mid = Dates.key(Dates.addDays(p.start, 12));
  final late = Dates.key(Dates.addDays(p.start, 22));
  final tasks = [
    for (final t in d.tasks)
      if (t.id == 'task-studio' || t.id == 'task-lettura')
        t.copyWith(levelHistory: [
          ...t.levelHistory,
          {...t.levelSnapshot(), 'until': t.id == 'task-studio' ? mid : late},
        ])
      else
        t,
  ];
  return d.copyWith(
    doneAt: doneAt,
    tasks: tasks,
    badges: {...d.badges, 'record:${Dates.key(p.start)}': mid},
  );
}

void main() {
  test('statistiche del mese chiuso e format sorteggiati', () {
    final d = richData();
    final p = lastMonth();
    final s = d.wrappedStats(p);
    expect(s.counted, p.days);
    expect(s.present, greaterThan(0));
    expect(s.points, greaterThan(0));
    expect(s.minutes, isNotEmpty);
    expect(s.levelUps.map((l) => l.task.id),
        containsAll(['task-studio', 'task-lettura']));
    expect(s.levelsGained, 2);
    expect(s.consistency, inInclusiveRange(0, 1));
    expect(s.push, inInclusiveRange(0, 1));

    final f = s.formats();
    expect(f.first, WrappedFormat.intro);
    expect(f[1], WrappedFormat.presence);
    expect(f.last, WrappedFormat.type);
    expect(f.length, lessThanOrEqualTo(3 + wrappedPoolPicks));
    for (final x in f) {
      expect(s.eligible(x), isTrue, reason: x.name);
    }
    // Stesso periodo, stesso sorteggio.
    expect(d.wrappedStats(p).formats(), f);
  });

  test('il sorteggio cambia da un mese all\'altro', () {
    final d = richData();
    final seen = <String>{};
    final p = lastMonth();
    final s = d.wrappedStats(p);
    for (var m = 1; m <= 12; m++) {
      final pool = [
        for (final f in WrappedFormat.values)
          if (s.eligible(f)) f,
      ]..shuffle(math.Random(wrappedSeed(WrappedPeriod.month(2026, m))));
      seen.add(pool.take(wrappedPoolPicks).map((e) => e.name).join(','));
    }
    expect(seen.length, greaterThan(6));
  });

  test('pallino: nuovo finche\' non lo apri', () {
    final d = richData();
    final l = d.latestWrapped;
    expect(l, isNotNull);
    expect(d.wrappedNew, isTrue);
    final seen = d.copyWith(wrappedSeen: {l!.key});
    expect(seen.wrappedNew, isFalse);
    // Persistenza.
    final back = AppData.fromJson(seen.toJson());
    expect(back.wrappedSeen, contains(l.key));
  });

  test('niente Wrapped senza abbastanza presenza', () {
    final d = buildEmptyData();
    expect(d.latestWrapped, isNull);
    expect(d.wrappedNew, isFalse);
  });

  test('tipo WAY sui due assi', () {
    expect(WrappedStats.typeOf(0.9, 0.1), WayType.metronome);
    expect(WrappedStats.typeOf(0.9, 0.6), WayType.engine);
    expect(WrappedStats.typeOf(0.3, 0.6), WayType.spark);
    expect(WrappedStats.typeOf(0.3, 0.1), WayType.explorer);
  });

  testWidgets('ogni format si disegna e la storia avanza', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final data = richData();
    // Un obiettivo mosso nel mese, per la slide degli obiettivi.
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: data)),
    ]);
    addTearDown(c.dispose);
    final n = c.read(appProvider.notifier);
    final p = lastMonth();
    final gid = n.createGoal(
        name: 'Peso', unit: GoalUnit.kg, customUnit: '', start: 82, target: 75);
    n.addGoalReading(gid, 81.5, day: Dates.addDays(p.start, 2));
    n.addGoalReading(gid, 79.6, day: Dates.addDays(p.start, 25));

    final s = c.read(appProvider).wrappedStats(p);
    final all = [
      for (final f in WrappedFormat.values)
        if (s.eligible(f)) f,
    ];
    for (final f in WrappedFormat.values) {
      if (!all.contains(f)) debugPrint('format senza dati nel fixture: ${f.name}');
    }
    for (final lang in [AppLang.it, AppLang.en]) {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: L10nScope(
          strings: S(lang),
          child: MaterialApp(
            theme: WayTheme.build(),
            home: WrappedScreen(
                key: ValueKey(lang), period: p, formatsOverride: all),
          ),
        ),
      ));
      for (var i = 0; i < all.length; i++) {
        await tester.pump(const Duration(milliseconds: 2500));
        expect(tester.takeException(), isNull, reason: all[i].name);
        if (all[i] == WrappedFormat.quiz) {
          await tester.tap(find.byType(InkWell).first);
          await tester.pump(const Duration(milliseconds: 500));
        }
        // Tocco a destra: slide successiva.
        await tester.tapAt(const Offset(330, 500));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    }
    expect(c.read(appProvider).wrappedSeen, contains(p.key));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('sezione del profilo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(overrides: [
      prefsProvider.overrideWithValue(prefs),
      bootstrapProvider.overrideWithValue(
          Bootstrap(mode: PrototypeMode.zero, data: richData())),
    ]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child: MaterialApp(
          theme: WayTheme.build(),
          home: const Scaffold(body: WrappedProfileSection()),
        ),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('NUOVO'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });
}
