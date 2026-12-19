import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/models/goal_engine.dart';
import 'package:way/models/goals.dart';
import 'package:way/data/seed.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/screens/goals_screen.dart';
import 'package:way/screens/weekly_recap_screen.dart';
import 'package:way/state/providers.dart';
import 'package:way/theme/way_theme.dart';

// Smoke test delle schermate degli Obiettivi: si costruiscono senza errori
// con obiettivi di ogni famiglia.

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(1080, 2340);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

Future<ProviderContainer> _container() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    prefsProvider.overrideWithValue(prefs),
    bootstrapProvider.overrideWithValue(Bootstrap(
        mode: PrototypeMode.zero,
        data: buildEmptyData().copyWith(onboarding: OnboardingState.finished))),
  ]);
  final n = c.read(appProvider.notifier);
  for (final u in GoalUnit.values) {
    final id = n.createGoal(
        name: 'Obiettivo ${u.name}',
        unit: u,
        customUnit: u == GoalUnit.custom ? 'pagine' : '',
        start: u == GoalUnit.kg ? 85 : 1,
        target: u == GoalUnit.kg ? 75 : 10);
    n.addGoalReading(id, u == GoalUnit.kg ? 84 : 2,
        day: Dates.addDays(Dates.today(), -3));
  }
  return c;
}

Widget _wrap(ProviderContainer c, Widget child) => UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child:
            MaterialApp(theme: WayTheme.build(), home: Scaffold(body: child)),
      ),
    );

void main() {
  testWidgets('tab Obiettivi', (tester) async {
    _phone(tester);
    final c = await _container();
    await tester.pumpWidget(_wrap(c, const GoalsScreen()));
    await tester.pump();
    expect(find.text('Obiettivi'), findsWidgets);
    expect(find.text('Obiettivo kg'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3)); // backup automatico
  });

  testWidgets('wizard', (tester) async {
    _phone(tester);
    final c = await _container();
    await tester.pumpWidget(_wrap(c, const GoalWizardScreen()));
    await tester.pump();
    expect(find.text('Nuovo obiettivo'), findsOneWidget);
    await tester.tap(find.text('Peso corporeo'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('pagina di ogni obiettivo e tracker', (tester) async {
    _phone(tester);
    final c = await _container();
    for (final g in c.read(appProvider).goals) {
      await tester.pumpWidget(_wrap(c, GoalPage(goalId: g.id)));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: g.unit.name);
    }
    await tester.pumpWidget(_wrap(c, const TrackerScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('traguardo: archivia o estendi', (tester) async {
    _phone(tester);
    final c = await _container();
    final n = c.read(appProvider.notifier);
    final id = n.createGoal(
        name: 'Corsa lunga', unit: GoalUnit.distance, start: 2, target: 5);
    n.addGoalReading(id, 5);
    await tester.pumpWidget(_wrap(c, const GoalsScreen()));
    await tester.pump();
    expect(find.text('TRAGUARDO RAGGIUNTO'), findsOneWidget);
    await tester.tap(find.text('Estendi'));
    await tester.pumpAndSettle();
    expect(find.text('Estendi “Corsa lunga”'), findsOneWidget);
    expect(find.textContaining('Livello di maestria'), findsOneWidget);
    await tester.tap(find.text('Estendi').last);
    await tester.pumpAndSettle();
    final g = c.read(appProvider).goalById(id)!;
    expect(g.active, isTrue);
    expect(g.level, 2);
    await tester.pumpWidget(_wrap(c, GoalPage(goalId: id)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Livello 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('riepilogo settimanale', (tester) async {
    _phone(tester);
    final c = await _container();
    await tester.pumpWidget(_wrap(c, const WeeklyRecapScreen()));
    await tester.pump();
    expect(find.text('Riepilogo della settimana'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3)); // backup automatico
  });
}
