import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:way/l10n/strings.dart';

import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../sheets/sheets.dart';
import '../state/providers.dart';
import '../widgets/common.dart';
import '../widgets/task_strip.dart';
import 'task_wizard.dart';

/// Tasks: qui si configura, non si esegue.
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  @override
  Widget build(BuildContext context) {
    final data = ref.watch(appProvider);
    final hasTasks = data.tasks.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 28),
            children: [
              SectionLabel(context.s.yourTasks),
              PrimaryButton(
                label: context.s.createNewTask,
                icon: Icons.add_rounded,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const TaskWizard()),
                  );
                },
              ),
              const SizedBox(height: 10),
              if (!hasTasks)
                EmptyStateBox(
                  icon: Icons.add,
                  title: context.s.nothingYet,
                  body: context.s.noTasksBody,
                ),
              for (final task in data.tasks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Opacity(
                    opacity: task.archived ? 0.45 : 1.0,
                    child: _TaskRow(task: task, inCore: data.isCore(task.id)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Riga di una task: tocco = dettaglio, pressione prolungata = opzioni (dove
/// si mette o toglie anche dalla Core Session, che ora vive negli Ambienti).
class _TaskRow extends ConsumerWidget {
  const _TaskRow({required this.task, required this.inCore});

  final Task task;
  final bool inCore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(appProvider).upgradeProgress(task);
    return GestureDetector(
      onTap: () => showTaskDetailSheet(context, ref, task),
      onLongPress: () => showTaskContextSheet(context, ref, task),
      child: TaskStrip(task: task, inCore: inCore, progress: progress),
    );
  }
}
