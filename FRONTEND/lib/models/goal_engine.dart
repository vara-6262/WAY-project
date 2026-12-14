import 'dart:math' as math;

import '../data/dates.dart';
import '../data/goal_catalog.dart';
import '../data/packs.dart';
import 'app_data.dart';
import 'goals.dart';
import 'models.dart';
import 'sabus_scoring.dart';

/// Letture derivate degli obiettivi (docs/obiettivi.md). Come per lo scoring,
/// niente stato proprio: tutto si ricava dal log, dalle task e dai goal salvati.
extension GoalEngine on AppData {
  Goal? goalById(String id) {
    for (final g in goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Task dell'albero di un obiettivo (spec 7), rami ritirati esclusi.
  List<Task> goalTasks(Goal g) => [
        for (final t in tasks)
          if (t.packId == g.packId && !t.archived) t,
      ];

  Task? goalValueTask(Goal g) =>
      g.valueTaskId == null ? null : taskById(g.valueTaskId!);

  /// L'obiettivo a cui appartiene una task (albero o task valore).
  Goal? goalOfTask(Task t) {
    for (final g in goals) {
      if (g.valueTaskId == t.id) return g;
      if (t.packId != null && g.packId == t.packId) return g;
    }
    return null;
  }

  /// Giorno ATTIVO dell'obiettivo: giorni dalla partenza, pause escluse (16).
  double goalActiveDay(Goal g, [DateTime? at]) => activeDaysBetween(
      g.createdOn, Dates.addDays(Dates.dayOf(at ?? Dates.today()), 1), pausedOn);

  // -------------------------------------------------------------- valore (5)

  /// Valore dell'obiettivo a fine giorno [at] (oggi incluso).
  double goalValue(Goal g, [DateTime? at]) {
    final until = Dates.key(at ?? Dates.today());
    final from = Dates.key(g.createdOn);
    switch (g.valueMode) {
      case ValueMode.maxOfTask:
        final t = goalValueTask(g);
        var best = g.start;
        if (t == null) return best;
        for (final e in log.entries) {
          if (e.key.compareTo(until) > 0) continue;
          final v = e.value[t.id];
          if (v == null || v <= 0) continue;
          best = g.descending ? math.min(best, v) : math.max(best, v);
        }
        return best;
      case ValueMode.reading:
        final r = goalReadings(g, until: until);
        if (r.isEmpty) return g.start;
        // Media dell'ultima settimana se le rilevazioni sono piu' fitte.
        final last = Dates.parse(r.last.day);
        final recent = r
            .where((x) =>
                !Dates.parse(x.day).isBefore(Dates.addDays(last, -6)))
            .map((x) => x.value)
            .toList();
        return recent.reduce((a, b) => a + b) / recent.length;
      case ValueMode.eventCount:
        final t = goalValueTask(g);
        var sum = g.start;
        if (t == null) return sum;
        for (final e in log.entries) {
          if (e.key.compareTo(from) < 0 || e.key.compareTo(until) > 0) {
            continue;
          }
          sum += e.value[t.id] ?? 0;
        }
        return sum;
      case ValueMode.tree:
        return goalTreeFraction(g);
      case ValueMode.streak:
        final t = goalValueTask(g);
        if (t == null) return 0;
        return derivedStreak(t, asOf: at).toDouble();
    }
  }

  /// Rilevazioni registrate (giorno, valore), in ordine.
  List<({String day, double value})> goalReadings(Goal g, {String? until}) {
    final t = goalValueTask(g);
    if (t == null) return const [];
    final out = <({String day, double value})>[];
    final keys = log.keys.toList()..sort();
    for (final k in keys) {
      if (until != null && k.compareTo(until) > 0) continue;
      final v = log[k]?[t.id];
      if (v != null && v > 0) out.add((day: k, value: v));
    }
    return out;
  }

  /// Osservazioni per l'adattamento del ritmo: (giorno attivo, valore).
  List<({double t, double v})> goalObservations(Goal g) {
    if (g.family != GoalFamily.result) return const [];
    final t = goalValueTask(g);
    if (t == null) return const [];
    final from = Dates.key(g.createdOn);
    final keys = log.keys.where((k) => k.compareTo(from) >= 0).toList()..sort();
    final out = <({double t, double v})>[];
    var run = g.start;
    var sum = g.start;
    for (final k in keys) {
      final v = log[k]?[t.id];
      if (v == null || v <= 0) continue;
      final day = Dates.parse(k);
      final at = goalActiveDay(g, day);
      switch (g.valueMode) {
        case ValueMode.maxOfTask:
          run = g.descending ? math.min(run, v) : math.max(run, v);
          out.add((t: at, v: run));
        case ValueMode.eventCount:
          sum += v;
          out.add((t: at, v: sum));
        default:
          out.add((t: at, v: v));
      }
    }
    return out;
  }

  /// Albero (identitari): media, su tutti i seed, di livello raggiunto per
  /// salute. Un ramo non ancora sbloccato vale 0 (spec 7.2).
  double goalTreeFraction(Goal g) {
    final tree = habitPackById(g.packId);
    if (tree == null || tree.seeds.isEmpty) return 0;
    var sum = 0.0;
    for (final s in tree.seeds) {
      final t = _seedTask(g, s.localKey);
      if (t == null) continue;
      // Un ramo sbloccato vale gia' qualcosa: (livello + 1) / (livelli + 1).
      final maxLv = s.upgrades.length;
      final lv = ((t.level + 1) / (maxLv + 1)).clamp(0.0, 1.0);
      sum += lv * taskHealth(t);
    }
    return sum / tree.seeds.length;
  }

  Task? _seedTask(Goal g, String key) {
    for (final t in tasks) {
      if (t.packId == g.packId && t.packSeedKey == key && !t.archived) return t;
    }
    return null;
  }

  /// Identitario completato (spec 7.2): tutto sbloccato, livello massimo,
  /// salute piena (ruggine sotto [identityRustMax]).
  static const double identityRustMax = 0.05;

  bool goalTreeComplete(Goal g) {
    final tree = habitPackById(g.packId);
    if (tree == null) return false;
    for (final s in tree.seeds) {
      final t = _seedTask(g, s.localKey);
      if (t == null) return false;
      if (t.level < s.upgrades.length) return false;
      if (derivedRust(t) > identityRustMax) return false;
    }
    return true;
  }

  // ------------------------------------------------------------ roadmap (6)

  List<GoalStep> goalRoadmap(Goal g) {
    if (g.family == GoalFamily.abstinence) {
      // Passi a tau, 2 tau, 3 tau: coincidono con la campana (spec 9).
      final tau = goalValueTask(g)?.tau ?? (g.target / 3).round();
      final reachedVals = {for (final r in g.reached) r.value};
      return [
        for (final r in g.reached)
          GoalStep(value: r.value, atDay: r.value, reachedOn: r.day),
        for (var i = 1; i <= 3; i++)
          if (!reachedVals.contains((tau * i).toDouble()))
            GoalStep(
                value: i == 3 ? g.target : (tau * i).toDouble(),
                atDay: (tau * i).toDouble()),
      ];
    }
    return roadmap(g);
  }

  GoalStep? goalNextStep(Goal g) {
    for (final s in goalRoadmap(g)) {
      if (!s.reached) return s;
    }
    return null;
  }

  /// Data stimata per un passo futuro (le pause future non si conoscono).
  DateTime goalStepDate(Goal g, GoalStep s) {
    final left = (s.atDay - goalActiveDay(g)).ceil();
    return Dates.addDays(Dates.today(), math.max(0, left));
  }

  DateTime goalEndDate(Goal g) {
    final left = (g.horizonDays - goalActiveDay(g)).ceil();
    return Dates.addDays(Dates.today(), math.max(0, left));
  }

  /// Valore atteso oggi dalla curva.
  double goalExpectedNow(Goal g) => expectedValue(g, goalActiveDay(g));

  /// Avanzamento [0,1] da partenza ad arrivo.
  double goalProgress(Goal g) {
    if (g.target == g.start) return 1;
    return ((goalValue(g) - g.start) / (g.target - g.start)).clamp(0.0, 1.0);
  }

  // ----------------------------------------------------------- benchmark (14)

  /// Settimane minime prima di mostrare il benchmark (tarabile).
  static const int benchWeeks = 4;

  /// Benchmark delle task dell'albero di un obiettivo di risultato.
  /// null = dati insufficienti.
  List<({Task task, String label, double? r})>? goalBenchmark(Goal g) {
    if (g.family != GoalFamily.result) return null;
    final weeks = goalActiveDay(g) / 7;
    if (weeks < benchWeeks || goalObservations(g).length < fitMinObservations) {
      return null;
    }
    var monday = Dates.mondayOf(Dates.dayOf(g.createdOn));
    final thisMonday = Dates.mondayOf(Dates.today());
    final mondays = <DateTime>[];
    while (monday.isBefore(thisMonday)) {
      mondays.add(monday);
      monday = Dates.addDays(monday, 7);
    }
    if (mondays.length < 3) return null;
    final delta = [
      for (final m in mondays)
        (goalValue(g, Dates.addDays(m, 6)) - goalValue(g, Dates.addDays(m, -1))) *
            (g.descending ? -1 : 1),
    ];
    final out = <({Task task, String label, double? r})>[];
    for (final t in goalTasks(g)) {
      if (t.id == g.valueTaskId || t.isRecord) continue;
      final adh = [for (final m in mondays) weekAdherence(t, m)];
      final r = pearson(adh, delta);
      final avgAdh = adh.reduce((a, b) => a + b) / adh.length;
      final moved = delta.reduce((a, b) => a + b);
      String label;
      if (r != null && r >= 0.3) {
        label = 'driving';
      } else if (avgAdh >= 0.7 && moved.abs() < g.granularity) {
        label = 'review';
      } else {
        label = 'neutral';
      }
      out.add((task: t, label: label, r: r));
    }
    return out;
  }

  /// Aderenza di una task nella settimana [monday]: occorrenze riuscite /
  /// occorrenze valutate (giorni presenti in cui si applicava).
  double weekAdherence(Task t, DateTime monday) {
    var due = 0, done = 0;
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (d.isAfter(Dates.today())) break;
      if (!wasPresent(d) || !existsOn(t, d) || !scheduledOn(t, d)) continue;
      due++;
      if (taskCounts(t, d)) done++;
    }
    return due == 0 ? 0 : done / due;
  }

  /// La task piu' arrugginita dell'albero (benchmark degli identitari).
  Task? goalWeakestTask(Goal g) {
    Task? worst;
    var r = 0.0;
    for (final t in goalTasks(g)) {
      final x = derivedRust(t);
      if (x > r) {
        r = x;
        worst = t;
      }
    }
    return worst;
  }

  // ---------------------------------------------------------- pausa (16)

  AppPause? get activePause {
    final k = Dates.key(Dates.today());
    for (final p in pauses) {
      if (p.contains(k)) return p;
    }
    return null;
  }

  AppPause? get pauseToAcknowledge {
    for (final p in pauses.reversed) {
      if (!p.acknowledged && p.to != null) return p;
    }
    return null;
  }

  bool _rawPresent(String k) {
    if (presentDays.contains(k) || reviewed.contains(k)) return true;
    final l = log[k];
    return l != null && l.isNotEmpty;
  }

  /// Rileva l'inattivita' e apre una pausa retroattiva (spec 16).
  /// - assenza: nessun giorno presente per [pauseAbsenceDays] giorni;
  /// - presenza vuota: negli ultimi [pauseEmptyWindow] giorni chiusi, meno
  ///   del [pauseEmptyShare] delle occorrenze di check e number registrato.
  AppData withInactivityDetected() {
    if (tasks.isEmpty) return this;
    final today = Dates.today();
    final yesterday = Dates.addDays(today, -1);
    // 1. Assenza: ultimo giorno presente prima di oggi.
    DateTime? lastPresent;
    for (var i = 1; i <= 120; i++) {
      final d = Dates.addDays(today, -i);
      if (_rawPresent(Dates.key(d))) {
        lastPresent = d;
        break;
      }
    }
    if (lastPresent != null) {
      final gapFrom = Dates.addDays(lastPresent, 1);
      final gap = yesterday.difference(gapFrom).inDays + 1;
      if (gap >= pauseAbsenceDays && !pausedOn(Dates.key(gapFrom))) {
        return _addPause(Dates.key(gapFrom), Dates.key(yesterday));
      }
    }
    // 2. Presenza vuota.
    final from = Dates.addDays(today, -pauseEmptyWindow);
    if (pausedOn(Dates.key(from)) || pausedOn(Dates.key(yesterday))) {
      return this;
    }
    var due = 0, done = 0, present = 0;
    for (var i = 0; i < pauseEmptyWindow; i++) {
      final d = Dates.addDays(from, i);
      final k = Dates.key(d);
      if (!_rawPresent(k)) continue;
      present++;
      for (final t in tasks) {
        if (t.archived || t.isBoosted) continue;
        if (t.kind != TaskKind.complete && t.kind != TaskKind.measure) continue;
        if (!existsOn(t, d) || !inScopeOn(t, d) || !scheduledOn(t, d)) continue;
        due++;
        if ((log[k]?[t.id] ?? 0) > 0) done++;
      }
    }
    if (present >= 2 && due >= 5 && done / due < pauseEmptyShare) {
      return _addPause(Dates.key(from), Dates.key(yesterday));
    }
    return this;
  }

  AppData _addPause(String from, String to) =>
      copyWith(pauses: [...pauses, AppPause(from: from, to: to)]);

  // ------------------------------------------------- riepilogo settimanale (15)

  /// Lunedi' dell'ultima settimana chiusa.
  DateTime get lastClosedMonday =>
      Dates.addDays(Dates.mondayOf(Dates.today()), -7);

  /// La settimana chiusa era tutta in pausa? (niente riepilogo)
  bool weekPaused(DateTime monday) {
    for (var i = 0; i < 7; i++) {
      if (!pausedOn(Dates.key(Dates.addDays(monday, i)))) return false;
    }
    return true;
  }

  bool get recapAvailable {
    if (tasks.isEmpty) return false;
    final m = lastClosedMonday;
    if (recapSeenWeek == Dates.key(m)) return false;
    if (weekPaused(m)) return false;
    for (var i = 0; i < 7; i++) {
      if (wasPresent(Dates.addDays(m, i))) return true;
    }
    return false;
  }

  /// Volume di una task number nella settimana [monday].
  double weekVolume(Task t, DateTime monday) {
    var s = 0.0;
    for (var i = 0; i < 7; i++) {
      s += log[Dates.key(Dates.addDays(monday, i))]?[t.id] ?? 0;
    }
    return s;
  }

  /// Record personali della settimana [monday] per una task number:
  /// miglior settimana e miglior singola occorrenza di sempre.
  ({bool bestWeek, bool bestDay}) weekRecords(Task t, DateTime monday) {
    final vol = weekVolume(t, monday);
    if (vol <= 0) return (bestWeek: false, bestDay: false);
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    var bestBefore = 0.0;
    final weekly = <String, double>{};
    var dayBefore = 0.0;
    var dayIn = 0.0;
    for (final e in log.entries) {
      final v = e.value[t.id];
      if (v == null || v <= 0) continue;
      if (e.key.compareTo(start) < 0) {
        final m = Dates.key(Dates.mondayOf(Dates.parse(e.key)));
        weekly[m] = (weekly[m] ?? 0) + v;
        dayBefore = math.max(dayBefore, v);
      } else if (e.key.compareTo(end) <= 0) {
        dayIn = math.max(dayIn, v);
      }
    }
    for (final v in weekly.values) {
      bestBefore = math.max(bestBefore, v);
    }
    final hadHistory = weekly.isNotEmpty;
    return (
      bestWeek: hadHistory && vol > bestBefore,
      bestDay: hadHistory && dayIn > dayBefore,
    );
  }

  /// Punti della settimana (dal ledger e dai punti di oggi).
  double weekPoints(DateTime monday) {
    var s = 0.0;
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (d.isAfter(Dates.today())) break;
      s += dayTotalPoints(d) ?? 0;
    }
    return s;
  }

  /// Level up avvenuti nella settimana (dallo storico dei livelli).
  List<Task> weekLevelUps(DateTime monday) {
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    return [
      for (final t in tasks)
        if (t.levelHistory.any((s) {
          final u = s['until'];
          return u is String && u.compareTo(start) >= 0 && u.compareTo(end) <= 0;
        }))
          t,
    ];
  }

  /// Ruggine di una task a fine della settimana precedente e di questa.
  ({double before, double after}) weekRust(Task t, DateTime monday) => (
        before: foldRustUpTo(t, Dates.addDays(monday, -1)),
        after: foldRustUpTo(t, Dates.addDays(monday, 6)),
      );

  List<String> badgesInWeek(DateTime monday) {
    final start = Dates.key(monday);
    final end = Dates.key(Dates.addDays(monday, 6));
    return [
      for (final e in badges.entries)
        if (e.value.compareTo(start) >= 0 && e.value.compareTo(end) <= 0) e.key,
    ];
  }

  // ------------------------------------------------- aggiornamento (6, 17)

  /// Aggiorna passi raggiunti, arrivo, ricalcolo settimanale del ritmo e
  /// badge. Idempotente: si puo' chiamare a ogni salvataggio.
  AppData withGoalsRefreshed() {
    if (goals.isEmpty) return this;
    final today = Dates.key(Dates.today());
    final monday = Dates.key(Dates.mondayOf(Dates.today()));
    final newBadges = Map<String, String>.from(badges);
    var changed = false;
    final next = <Goal>[];
    for (var g in goals) {
      if (g.status == GoalStatus.paused) {
        next.add(g);
        continue;
      }
      // Ricalcolo del ritmo, una volta a settimana (spec 6.3).
      if (g.fitWeek != monday && g.family == GoalFamily.result) {
        final fitted = fitHorizon(g, goalObservations(g));
        g = g.copyWith(
          fitWeek: monday,
          horizonDays:
              fitted == null ? null : adaptHorizon(g.horizonDays, fitted),
        );
        changed = true;
      }
      final v = goalValue(g);
      final reached = [...g.reached];
      for (final s in goalRoadmap(g)) {
        if (s.reached) continue;
        if (!passes(g, v, s.value)) break;
        reached.add(ReachedStep(value: s.value, day: today));
        final n = reached.length;
        newBadges.putIfAbsent(n == 1 ? 'first_step:${g.id}' : 'step:${g.id}:$n',
            () => today);
        if (_recentlyPaused()) {
          newBadges.putIfAbsent('comeback:${g.id}', () => today);
        }
      }
      if (reached.length != g.reached.length) {
        g = g.copyWith(reached: reached);
        changed = true;
      }
      final done = g.family == GoalFamily.identity
          ? goalTreeComplete(g)
          : passes(g, v, g.target);
      if (done && g.reachedOn == null) {
        g = g.copyWith(status: GoalStatus.reached, reachedOn: today);
        newBadges.putIfAbsent('goal:${g.id}', () => today);
        if (g.family == GoalFamily.abstinence) {
          newBadges.putIfAbsent('clean:${g.id}', () => today);
        }
        changed = true;
      }
      next.add(g);
    }
    if (!changed && newBadges.length == badges.length) return this;
    return copyWith(goals: next, badges: newBadges);
  }

  bool _recentlyPaused() {
    final limit = Dates.key(Dates.addDays(Dates.today(), -30));
    return pauses.any((p) => p.to != null && p.to!.compareTo(limit) >= 0);
  }

  /// Badge dei record della settimana chiusa (spec 15, 17).
  AppData withWeekRecordBadges() {
    final m = lastClosedMonday;
    final id = 'record:${Dates.key(m)}';
    if (badges.containsKey(id)) return this;
    for (final t in tasks) {
      if (t.archived || t.kind != TaskKind.measure || t.isRecord) continue;
      final r = weekRecords(t, m);
      if (r.bestWeek) {
        return copyWith(badges: {
          ...badges,
          id: Dates.key(Dates.addDays(m, 6)),
        });
      }
    }
    return this;
  }
}

/// Modello di un obiettivo salvato.
GoalTemplate? templateOf(Goal g) => goalTemplateById(g.templateId);
