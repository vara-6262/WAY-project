import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import '../widgets/common.dart';
import 'places_screen.dart';
import 'tasks_screen.dart';

enum HabitsView { tasks, places }

/// Quale meta' di Abitudini e' aperta: la Home la cambia quando porta
/// l'utente agli ambienti.
final habitsViewProvider = StateProvider<HabitsView>((ref) => HabitsView.tasks);

/// Abitudini: un solo posto per configurare, con le task e gli ambienti che le
/// raggruppano. Prima erano due tab separate con la stessa funzione.
class HabitsScreen extends ConsumerWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(habitsViewProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(eyebrow: context.s.tasksEyebrow, title: context.s.navHabits),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Segmented<HabitsView>(
            values: HabitsView.values,
            labels: [context.s.habitsTasks, context.s.habitsPlaces],
            selected: view,
            onChanged: (v) => ref.read(habitsViewProvider.notifier).state = v,
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: view.index,
            children: const [TasksScreen(), PlacesScreen()],
          ),
        ),
      ],
    );
  }
}
