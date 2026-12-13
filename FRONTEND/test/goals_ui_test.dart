import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/goal_catalog.dart';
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
        data: buildEmptyData().copyWith(
            onboarding: OnboardingState.finished))),
  ]);
  final n = c.read(appProvider.notifier);
  for (final t in goalTemplates) {
    n.createGoal(t,
        start: t.defaultStart,
        target: t.defaultTarget,
        name: t.askName ? 'Smettere di fumare' : null);
  }
  final run = c.read(appProvider).goals.firstWhere((g) => g.templateId == 'run');
  final w = c.read(appProvider).goals.firstWhere((g) => g.templateId == 'weight');
  n.recordGoalValue(w, 79);
  final runTask = c.read(appProvider).taskById(run.valueTaskId!)!;
  n.setValue(runTask, 4, day: Dates.addDays(Dates.today(), -3));
  return c;
}

Widget _wrap(ProviderContainer c, Widget child) => UncontrolledProviderScope(
      container: c,
      child: L10nScope(
        strings: const S(AppLang.it),
        child: MaterialApp(theme: WayTheme.build(), home: Scaffold(body: child)),
      ),
    );

void main() {
  testWidgets('tab Obiettivi', (tester) async {
    _phone(tester);
    final c = await _container();
    await tester.pumpWidget(_wrap(c, const GoalsScreen()));
    await tester.pump();
    expect(find.text('Obiettivi'), findsWidgets);
    expect(find.text('Correre X km di fila'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3)); // backup automatico
  });

  testWidgets('catalogo e creazione', (tester) async {
    _phone(tester);
    final c = await _container();
    await tester.pumpWidget(_wrap(c, const GoalCatalogScreen()));
    await tester.pump();
    expect(tester.takeException(), isNull);
    for (final t in goalTemplates) {
      await tester.pumpWidget(_wrap(c, GoalCreateScreen(template: t)));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: t.id);
    }
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('dettaglio di ogni obiettivo', (tester) async {
    _phone(tester);
    final c = await _container();
    for (final g in c.read(appProvider).goals) {
      await tester.pumpWidget(_wrap(c, GoalDetailScreen(goalId: g.id)));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: g.templateId);
    }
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
