import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:way/data/dates.dart';
import 'package:way/data/seed.dart';
import 'package:way/fx/fx_controller.dart';
import 'package:way/fx/progress_alerts.dart';
import 'package:way/l10n/strings.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';

Task _task(String id) => Task(
      id: id,
      name: id,
      iconKey: 'check',
      description: '',
      days: const [0, 1, 2, 3, 4, 5, 6],
      criteria: const [],
      kind: TaskKind.complete,
      reward: RewardCurve.linear,
      target: 1,
      period: DomainPeriod.daily,
      level: 0,
      startMin: 0,
      endMin: 24 * 60,
      createdOn: Dates.addDays(Dates.today(), -60),
    );

String _k(int daysAgo) => Dates.key(Dates.addDays(Dates.today(), -daysAgo));

Set<String> _present(int days) => {for (var i = days; i >= 0; i--) _k(i)};

/// [done] = giorni fa in cui le task in [ids] sono state fatte.
Map<String, Map<String, double>> _log(List<String> ids, Iterable<int> done) => {
      for (final i in done) _k(i): {for (final id in ids) id: 1.0},
    };

AppData _data(List<Task> tasks, Map<String, Map<String, double>> log,
        {Map<String, int> ledgerPct = const {}}) =>
    buildEmptyData().copyWith(
      tasks: tasks,
      coreIds: [for (final t in tasks) t.id],
      log: log,
      presentDays: _present(30),
      ledgerPct: ledgerPct,
    );

AppData _checkToday(AppData d, List<String> ids) {
  final log = Map<String, Map<String, double>>.from(d.log);
  log[_k(0)] = {...?log[_k(0)], for (final id in ids) id: 1.0};
  return d.copyWith(log: log);
}

const _s = S(AppLang.it);

void main() {
  group('serie migliore', () {
    test('esclude la serie in corso', () {
      expect(ProgressAlerts.bestPastRun([true, true, false, true, true, true]),
          2);
      expect(ProgressAlerts.bestPastRun([true, true, true, false]), 3);
      expect(ProgressAlerts.bestPastRun([]), 0);
    });
  });

  group('record di streak di una task', () {
    // Serie vecchia di 4 (9..6 giorni fa), buco 5 giorni fa, serie in corso
    // di 4 (4..1 giorni fa): il check-in di oggi la porta a 5 e batte il 4.
    final a = _task('a');
    final before = _data([a], _log(['a'], [9, 8, 7, 6, 4, 3, 2, 1]));

    test('scatta quando la serie supera il record', () {
      final after = _checkToday(before, ['a']);
      final out = ProgressAlerts.records(before, after, _s);
      expect(out.map((e) => e.notification.title),
          contains(_s.alertRecordTaskStreak('a', 5)));
      expect(out.every((e) => e.tone == AlertTone.record), isTrue);
    });

    test('non scatta se la serie era gia\' sopra il record', () {
      // Serie vecchia di 2: la serie in corso (4) era gia' oltre ieri.
      final b = _data([a], _log(['a'], [7, 6, 4, 3, 2, 1]));
      final out = ProgressAlerts.records(b, _checkToday(b, ['a']), _s);
      expect(
          out.where((e) => e.notification.title.contains('streak')), isEmpty);
    });

    test('nessun avviso senza check-in', () {
      expect(ProgressAlerts.records(before, before, _s), isEmpty);
    });
  });

  group('record di task completate', () {
    test('serve abbastanza storico, poi scatta oltre il massimo', () {
      final ts = [for (final id in ['a', 'b', 'c', 'd']) _task(id)];
      // 10 giorni con 3 task fatte (b, c, d) e nessuna serie spezzata utile.
      final log = <String, Map<String, double>>{
        for (var i = 1; i <= 10; i++) _k(i): {'b': 1, 'c': 1, 'd': 1},
      };
      final ledger = {for (var i = 1; i <= 10; i++) _k(i): 75};
      final before = _checkToday(
          _data(ts, log, ledgerPct: ledger), ['b', 'c', 'd']);
      final after = _checkToday(before, ['a']);
      expect(ProgressAlerts.doneCount(before, Dates.today()), 3);
      expect(ProgressAlerts.doneCount(after, Dates.today()), 4);
      final titles = ProgressAlerts.records(before, after, _s)
          .map((e) => e.notification.title);
      expect(titles, contains(_s.alertRecordCount(4)));

      // Con meno di una settimana di storico non e' un record.
      final short = {for (var i = 1; i <= 3; i++) _k(i): 75};
      final b2 = before.copyWith(ledgerPct: short);
      final a2 = after.copyWith(ledgerPct: short);
      expect(
          ProgressAlerts.records(b2, a2, _s)
              .map((e) => e.notification.title),
          isNot(contains(_s.alertRecordCount(4))));
    });
  });

  group('ruggine e bonus', () {
    test('la prima volta fissa la base in silenzio, poi tace se non cambia',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final a = _task('a');
      final d = _data([a], _log(['a'], [for (var i = 1; i <= 20; i++) i]));
      final alerts = ProgressAlerts(prefs);
      expect(alerts.trend(d, _s), isEmpty);
      expect(alerts.trend(d, _s), isEmpty);
      // La base sopravvive a un riavvio.
      expect(ProgressAlerts(prefs).trend(d, _s), isEmpty);
    });

    test('ruggine cresciuta da quando l\'app era chiusa: avviso', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final a = _task('a');
      // Sana: fatta ogni giorno.
      final healthy = _data([a], _log(['a'], [for (var i = 1; i <= 20; i++) i]));
      // Stessa storia, ma il giro di fine giornata ha fatto salire la
      // ruggine della task (giorni saltati): il bonus va in pausa.
      final rusty = _data([a.copyWith(rust: 0.9)],
          _log(['a'], [for (var i = 1; i <= 20; i++) i]));
      final alerts = ProgressAlerts(prefs)..rebase(healthy);
      final out = alerts.trend(rusty, _s);
      expect(out, isNotEmpty);
      expect(out.first.tone, AlertTone.down);
      expect(out.first.notification.title, _s.alertRustUp('a'));
      // Annunciata una volta: con lo stesso stato non si ripete.
      expect(alerts.trend(rusty, _s), isEmpty);
    });

    test('cambio di scope: nessun avviso', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final a = _task('a'), b = _task('b');
      final one = _data([a], _log(['a'], [for (var i = 1; i <= 20; i++) i]));
      final two = _data([a, b], _log(['a'], [for (var i = 1; i <= 20; i++) i]));
      final alerts = ProgressAlerts(prefs)..rebase(one);
      expect(alerts.trend(two, _s), isEmpty);
    });
  });

  group('coda della capsula', () {
    test('un avviso in coda aspetta il premio e poi compare', () async {
      final fx = FxController();
      var shown = 0;
      fx.notify(const FxNotification(title: 'premio'),
          hold: const Duration(milliseconds: 20));
      fx.enqueue(const FxNotification(title: 'record'),
          hold: const Duration(milliseconds: 20), onShow: () => shown++);
      expect(fx.notification?.title, 'premio');
      expect(shown, 0);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(fx.notification?.title, 'record');
      expect(shown, 1);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(fx.notification, isNull);
      fx.dispose();
    });
  });
}
