import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/services/notifications.dart';

Task _task(String id, {int startMin = 0, int endMin = 23 * 60}) => Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      level: 0,
      period: DomainPeriod.daily,
      startMin: startMin,
      endMin: endMin,
      createdOn: Dates.addDays(Dates.today(), -30),
    );

void main() {
  // Issue #40: una codipendente (orario di default 0-23) riceveva sempre
  // "scade tra 30/10 minuti" a fine giornata, anche col trigger saltato e
  // quindi con la task gia' fallita.
  group('promemoria delle codipendenti', () {
    final today = Dates.today();
    final key = Dates.key(today);
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final trig = _task('a', startMin: 0, endMin: 24 * 60);

    AppData data(Task dep, {int? trigDoneMin}) => buildEmptyData().copyWith(
          tasks: [trig, dep],
          coreIds: const ['a', 'b'],
          log: trigDoneMin == null
              ? const {}
              : {
                  key: {'a': 1.0},
                },
          doneAt: trigDoneMin == null
              ? const {}
              : {
                  key: {'a': trigDoneMin},
                },
          presentDays: {key},
        );

    List<Reminder> depReminders(AppData d) => NotificationService()
        .reminders(d)
        .where((r) => r.taskId == 'b' || r.text.startsWith('b:'))
        .toList();

    test('trigger non fatto: nessun promemoria (oggi e giorni futuri)', () {
      final dep = _task('b').copyWith(triggerId: 'a', windowMinutes: 60);
      expect(depReminders(data(dep)), isEmpty);
    });

    test('trigger fatto: scadenze sulla finestra vera del trigger', () {
      final dep = _task('b').copyWith(triggerId: 'a', windowMinutes: 60);
      final r = depReminders(data(dep, trigDoneMin: nowMin));
      final close = DateTime(today.year, today.month, today.day, 0, nowMin + 60);
      expect(r.map((x) => x.when).toList(), [
        close.subtract(const Duration(minutes: 30)),
        close.subtract(const Duration(minutes: 10)),
      ]);
      // Niente piu' l'avviso alle 22:30/22:50 dell'orario di default.
      expect(
          r.where((x) =>
              x.when ==
              DateTime(today.year, today.month, today.day, 22, 30)),
          isEmpty);
    });

    test('finestra gia\' persa (task fallita): nessun promemoria', () {
      final dep = _task('b').copyWith(triggerId: 'a', windowMinutes: 5);
      expect(depReminders(data(dep, trigDoneMin: nowMin - 30)), isEmpty);
    }, skip: nowMin < 30 ? 'troppo presto nella giornata' : false);

    test('task gia\' completata: nessun promemoria', () {
      final dep = _task('b').copyWith(triggerId: 'a', windowMinutes: 60);
      final d = data(dep, trigDoneMin: nowMin).copyWith(log: {
        key: {'a': 1.0, 'b': 1.0},
      });
      expect(depReminders(d), isEmpty);
    });
  });
}
