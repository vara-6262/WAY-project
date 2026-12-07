import 'dart:math' as math;

import '../data/dates.dart';
import '../data/packs.dart';
import 'app_data.dart';
import 'models.dart';

/// Logica di punteggio di Sabus, iniettata sul modello di WAY (additiva):
/// punti con moltiplicatore di livello, number nerfato (al target = 0.5*target;
/// l'esponenziale premia le unità e accelera oltre il target), bonus da streak,
/// e streak DERIVATO dal log. Non tocca percentOf/dayScore esistenti.
// ---- Costanti number (tarabili) ----
const double _numBase = 2.0;       // un number a target vale 2x una checklist
const double _expPolar = 1.2;      // polarizzazione (3x): k = 1 + 1.2*livello
const double _levelK = 0.7;        // pendenza del moltiplicatore di livello (m = 1 + _levelK*livello)
// ---- Costanti astinenza ----
const double _absFloor = 0.3;   // reward minimo di mantenimento
const double _absPeak = 3.0;    // reward massimo al picco della campana

/// Punti di un number: curva su p = v/target (normalizzata sul PROPRIO target).
/// - a target (p>=1) vale `mult` (comparabile a una checklist, qualunque target);
/// - sotto target: lineare (m*p) oppure polarizzata (m*p^k, k=1+alpha*level)
///   per l'esponenziale -> salendo di livello i valori bassi rendono sempre meno
///   e il grosso del reward si concentra vicino al target;
/// - sopra target: piccolo extra cappato (il superamento non e' il focus).
/// Punti di un number al progresso [p] (0..1) a un dato [level]. Usata per
/// disegnare la curva di crescita nel dettaglio (si ferma a target, p<=1).
double numberCurvePoint(Task t, double p, int level) {
  final mult = 1 + _levelK * level;
  final k = t.reward == RewardCurve.exponential ? 1 + _expPolar * level : 1.0;
  final pc = p < 0 ? 0.0 : (p > 1 ? 1.0 : p);
  return _numBase * mult * math.pow(pc, k).toDouble();
}

double _numberPoints(
    double v, double target, double mult, int level, RewardCurve curve) {
  if (target <= 0) return 0.0;
  final p = v / target;
  // L'esponenziale resta esponenziale anche oltre il target (p^k per ogni p);
  // il lineare resta lineare. Nessun raccordo/linearizzazione a target.
  final factor = curve == RewardCurve.exponential
      ? math.pow(p, 1 + _expPolar * level).toDouble()
      : p;
  return _numBase * mult * factor;
}

/// Campana dell'astinenza: cresce nella fase critica (picco a n=tau), poi cala.
double _bell(int n, int tau, double mult) {
  final x = tau <= 0 ? 0.0 : n / tau;
  return mult * (_absFloor + _absPeak * x * math.exp(1 - x));
}

extension SabusScoring on AppData {
  /// Giorno di PRESENZA: l'utente ha interagito (ha un log non vuoto, lo ha
  /// rivisto, o ha confermato la presenza). I giorni assenti sono neutri.
  bool wasPresent(DateTime day) {
    final k = Dates.key(day);
    if (presentDays.contains(k)) return true;
    final l = log[k];
    if (l != null && l.isNotEmpty) return true;
    return reviewed.contains(k);
  }

  // Soglie del ciclo di vita
  static const int weeksToUpgrade = 2; // ~2 settimane del ritmo della task
  static const int upgradeFloor = 3; // minimo occorrenze per un upgrade
  static const int failThreshold = 3; // fallimenti per la riconfigurazione
  static const double overshootCapK = 0.3; // sconto max soglia da overshoot
  static const double consistencyCapK = 0.3; // sconto max soglia da consistenza
  static const double promptCapK = 0.2; // sconto max soglia da tempestività (nudge)
  static const double absEndK = 3.0; // fine astinenza a ~absEndK * tau
  // Ruggine (trascuramento): tarabili.
  static const double rustGrowK = 0.3; // crescita asintotica per occorrenza mancata
  static const double rustRepairK = 0.3; // riparazione lineare per occorrenza riuscita
  static const int rustRepairRun = 2; // completamenti CONSECUTIVI prima che la riparazione parta
  static const int rustWindowDays = 60; // finestra di fold dello storico
  static const double rustCutK = 0.5; // taglio massimo della % giorno dalla ruggine

  // Settimanale + mantenimento

  bool isWeekly(Task t) => t.period == DomainPeriod.weekly;

  bool weekHasScheduled(Task t, DateTime monday) {
    for (var i = 0; i < 7; i++) {
      if (t.activeOn(Dates.addDays(monday, i))) return true;
    }
    return false;
  }

  /// La settimana [monday] e' riuscita: la task ha contato in almeno un giorno
  /// previsto (fino a [upTo] incluso, per non valutare il futuro).
  bool weekCounted(Task t, DateTime monday, {DateTime? upTo}) {
    final limit = upTo ?? Dates.addDays(monday, 6);
    for (var i = 0; i < 7; i++) {
      final d = Dates.addDays(monday, i);
      if (d.isAfter(limit)) break;
      if (t.activeOn(d) && taskCounts(t, d)) return true;
    }
    return false;
  }

  /// Occorrenze previste a settimana (frequenza della task).
  int weeklyOccurrences(Task t) {
    if (isWeekly(t)) return 1;
    return t.days.isEmpty ? 7 : t.days.length;
  }

  /// Punti effettivi di una task in un giorno (solo l'occorrenza, niente eco).
  double taskDayEarned(Task t, DateTime day) {
    if (!appliesOn(t, day)) return 0;
    if (isWeekly(t) && !taskCounts(t, day)) return 0;
    return taskPoints(t, day);
  }

  /// Punti attesi di una task in un giorno (denominatore della percentuale).
  /// Usa [scheduledOn] (non [appliesOn]): le codipendenti contano nel
  /// denominatore anche prima che il trigger sia fatto.
  double taskDayExpected(Task t, DateTime day) {
    if (!scheduledOn(t, day)) return 0;
    if (isWeekly(t) && !taskCounts(t, day)) return 0;
    return expectedAtTarget(t);
  }

  /// Statistiche recenti (finestra) per modulare la soglia:
  /// - successRate: regolarita' (occorrenze riuscite / previste), in [0,1]
  /// - overshoot: superamento medio del target per i number, gia' cappato [0, overshootCapK]
  ({double successRate, double overshoot}) recentStats(Task t, {int window = 14}) {
    final ref = Dates.dayOf(DateTime.now());
    // La consistenza conta solo DALL'ultimo reset (upgrade/reconfig/Mantieni):
    // dopo un upgrade la task ha nuovi requisiti, la storia vecchia non vale.
    final floor = t.streakSince ?? t.createdOn;
    var day = Dates.addDays(ref, -1);
    var scheduled = 0, counted = 0;
    var overSum = 0.0;
    var overN = 0;
    for (var i = 0; i < 400 && scheduled < window; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      if (appliesOn(t, day)) {
        scheduled++;
        if (taskCounts(t, day)) {
          counted++;
          if (t.kind == TaskKind.measure && t.target > 0) {
            final v = valueOf(t, day);
            overSum += (v / t.target - 1).clamp(0.0, overshootCapK);
            overN++;
          }
        }
      }
      day = Dates.addDays(day, -1);
    }
    return (
      successRate: scheduled == 0 ? 0.0 : counted / scheduled,
      overshoot: overN == 0 ? 0.0 : overSum / overN,
    );
  }

  /// Tempestività recente: quanto in fretta, dall'apertura della finestra del
  /// trigger, la codipendente viene completata. In [0,1], curva SATURA (reagire
  /// subito vale quasi il massimo; non è una gara al secondo). Conta solo dove
  /// c'è una finestra vera, cioè le codipendenti; 0 altrove o senza dati.
  double recentPromptness(Task t, {int window = 14}) {
    if (!t.isCodependent) return 0.0;
    final floor = t.streakSince ?? t.createdOn;
    var day = Dates.addDays(Dates.dayOf(DateTime.now()), -1);
    var n = 0;
    var sum = 0.0;
    for (var i = 0; i < 400 && n < window; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      if (appliesOn(t, day) && taskCounts(t, day)) {
        final trigId = resolveTriggerId(t);
        final done = doneMinute(t.id, day);
        final trigDone = trigId != null ? doneMinute(trigId, day) : null;
        if (done != null && trigDone != null) {
          final len =
              t.windowMinutes > 0 ? t.windowMinutes : (24 * 60 - trigDone);
          if (len > 0) {
            final f = ((done - trigDone) / len).clamp(0.0, 1.0);
            // Satura vicino al trigger (f piccolo -> ~1), cala dopo. Monotòna.
            sum += 1 - f * f;
            n++;
          }
        }
      }
      day = Dates.addDays(day, -1);
    }
    return n == 0 ? 0.0 : sum / n;
  }

  /// Soglia BASE (senza sconti), per famiglia.
  /// Soglia BASE derivata dalla FREQUENZA: occorrenze a settimana x weeksToUpgrade,
  /// con un pavimento. Cosi' una task a giorni alterni non richiede un mese.
  int upgradeBase(Task t) {
    final perWeek = weeklyOccurrences(t);
    final b = perWeek * weeksToUpgrade;
    return b < upgradeFloor ? upgradeFloor : b;
  }

  /// Soglia di successi per l'upgrade. Per le giornaliere complete/misura e'
  /// scontata da consistenza (regolarita' recente) e overshoot (cappato).
  /// I due sconti hanno un tetto naturale: niente pavimento esplicito.
  int upgradeThreshold(Task t) {
    // Recovery post-downgrade: sotto il picco la soglia e' fissa (impalcatura).
    // Simmetria col downgrade (3 mancanze giu' / 3 successi su). Niente sconti
    // consistenza/overshoot qui: stai riconquistando terreno gia' provato.
    if (t.level < t.peakLevel) return upgradeFloor;
    final base = upgradeBase(t);
    if (t.kind == TaskKind.abstinence || t.period == DomainPeriod.weekly) {
      return base; // astinenza non usa succ; settimanale ha gia' soglia bassa
    }
    // Mantenimento: riceve lo sconto consistenza (overshoot = 0 per sua natura).
    final st = recentStats(t);
    final consDiscount = consistencyCapK * st.successRate; // [0, 0.3]
    final overDiscount = st.overshoot; // gia' [0, 0.3]
    // Terzo sconto: tempestività (solo codipendenti con finestra). Nudge, mai
    // penalità: accorcia la soglia quando si reagisce in fretta al trigger.
    final promptDiscount = promptCapK * recentPromptness(t); // [0, 0.2]
    final eff =
        base * (1 - consDiscount) * (1 - overDiscount) * (1 - promptDiscount);
    final r = eff.round();
    return r < 1 ? 1 : r;
  }

  /// Successi che mancano all'upgrade (0 se gia' pronta).
  int upgradeRemaining(Task t) {
    final r = upgradeThreshold(t) - derivedStreak(t);
    return r < 0 ? 0 : r;
  }

  /// Avanzamento [0,1] verso il prossimo upgrade: stessa soglia della Home
  /// ([upgradeThreshold]). Astinenza: verso la conclusione (absEndK * tau).
  /// Consolidata o archiviata: piena.
  double upgradeProgress(Task t) {
    if (t.locked || t.archived) return 1.0;
    final s = derivedStreak(t);
    final goal = t.kind == TaskKind.abstinence
        ? (absEndK * t.tau).round()
        : upgradeThreshold(t);
    if (goal <= 0) return 1.0;
    return (s / goal).clamp(0.0, 1.0);
  }

  /// Giorni consecutivi chiusi al 100% (stessa % dell'anello: dayPercentSabus).
  /// I giorni senza dati (liberi o assenti) non spezzano la serie. Oggi conta
  /// solo se gia' vinto: un oggi in corso non spezza.
  int dayWinStreak() {
    final today = Dates.today();
    var n = 0;
    for (var i = 0; i < 400; i++) {
      final d = Dates.addDays(today, -i);
      final p = dayPercentSabus(d);
      if (p == null) continue;
      if (p >= 100) {
        n++;
      } else if (i != 0) {
        break;
      }
    }
    return n;
  }

  /// Fallimenti che mancano alla riconfigurazione.
  int reconfigRemaining(Task t) {
    final r = failThreshold - t.fail;
    return r < 0 ? 0 : r;
  }

  bool upgradeReady(Task t) {
    if (t.kind == TaskKind.abstinence || t.archived || t.locked) return false;
    // Task di pack: upgrade solo se c'e' un passo pre-scriptato per il livello.
    if (t.isPackTask) {
      final seed = packSeed(t.packId!, t.packSeedKey);
      if (seed == null || t.level >= seed.upgrades.length) return false;
    }
    return derivedStreak(t) >= upgradeThreshold(t);
  }

  /// Il prossimo passo di upgrade pre-scriptato (null se non e' un pack o e'
  /// a fine progressione).
  PackUpgrade? packNextUpgrade(Task t) {
    if (!t.isPackTask) return null;
    final seed = packSeed(t.packId!, t.packSeedKey);
    if (seed == null || t.level >= seed.upgrades.length) return null;
    return seed.upgrades[t.level];
  }

  /// La finestra di OGGI e' gia' passata senza che la task sia stata completata?
  /// Vale solo per complete/measure (gli altri tipi falliscono con regole loro).
  /// Codipendente: passata solo se il trigger e' stato fatto e il tempo e'
  /// scaduto. Timeframe fisso: ora oltre l'orario di fine.
  bool windowPassedToday(Task t) {
    if (t.kind != TaskKind.complete && t.kind != TaskKind.measure) return false;
    final today = Dates.today();
    if (!appliesOn(t, today)) return false;
    if (taskCounts(t, today)) return false;
    if (t.isCodependent) {
      final trig = resolveTriggerId(t);
      if (trig == null) return false;
      final w = windowNow(t);
      return !w.open && doneMinute(trig, today) != null;
    }
    final now = DateTime.now();
    return now.hour * 60 + now.minute >= t.end * 60;
  }

  /// Fallimenti "live": lo storico piu' il fallimento di oggi se la finestra e'
  /// gia' passata (su un giorno presente). Cosi' la riconfigurazione e' pronta
  /// appena la task esce dalla finestra, non il giorno dopo.
  int derivedFail(Task t) =>
      t.fail +
      (wasPresent(Dates.today()) && windowPassedToday(t) ? 1 : 0);

  // Le task di pack non si riconfigurano liberamente (sono immutabili).
  bool reconfigReady(Task t) =>
      !t.isPackTask &&
      t.kind != TaskKind.abstinence &&
      !t.archived &&
      derivedFail(t) >= failThreshold;

  /// C'e' un'azione di evoluzione pendente (archivia/riconfigura/upgrade)?
  /// Usata per NON bloccare la card quando esce dalla finestra: review e
  /// upgrade restano eseguibili a prescindere dal timeframe.
  bool evolvePending(Task t) =>
      abstinenceConcluded(t) || reconfigReady(t) || upgradeReady(t);
  /// Task da mostrare in Home oggi: previste oggi, ma le settimanali gia'
  /// completate questa settimana spariscono dal pool disponibili.
  /// La task e' dentro la sua finestra oraria in questo momento?
  bool inWindowNow(Task t) {
    // Codipendenza: la finestra non e' l'orario fisso ma quella del trigger.
    if (t.isCodependent) return windowNow(t).open;
    final now = DateTime.now();
    final nowM = now.hour * 60 + now.minute;
    return nowM >= t.start * 60 && nowM < t.end * 60;
  }

  /// Task di oggi secondo il filtro della Home.
  List<Task> tasksForFilter(HomeFilter f) {
    final today = Dates.today();
    final hiddenSet =
        hiddenDay == Dates.key(today) ? hidden.toSet() : const <String>{};
    bool weeklySatisfied(Task t) =>
        isWeekly(t) && weekCounted(t, Dates.mondayOf(today), upTo: today);
    bool isDone(Task t) => percentOf(t, today) >= 100;
    return tasksFor(today).where((t) {
      switch (f) {
        case HomeFilter.disponibili:
          // Una task "completa" resta disponibile se c'e' ancora qualcosa da
          // fare: un number puo' sforare il target per piu' punti, e una task
          // pronta all'upgrade si puo' far salire di livello da qui.
          final keepDespiteDone =
              t.kind == TaskKind.measure || upgradeReady(t);
          return !hiddenSet.contains(t.id) &&
              !weeklySatisfied(t) &&
              (!isDone(t) || keepDespiteDone) &&
              inWindowNow(t);
        case HomeFilter.tutte:
          return true;
      }
    }).toList(growable: false);
  }

  bool abstinenceConcluded(Task t) =>
      t.kind == TaskKind.abstinence &&
      !t.archived &&
      derivedStreak(t) >= (absEndK * t.tau).round();

  double sabusMult(Task t) => 1 + _levelK * t.level; // livello 0 = base

  /// La task esiste in [day]? Prima di createdOn non conta e non da' punti.
  bool existsOn(Task t, DateTime day) =>
      t.createdOn == null ||
      !Dates.dayOf(day).isBefore(Dates.dayOf(t.createdOn!));

  /// La task "si applica" (entra nel punteggio) in [day]?
  /// - Indipendente: nei suoi giorni (activeOn).
  /// - Codipendente (gate): solo nei giorni in cui il TRIGGER e' stato
  ///   completato, cioe' la finestra si e' aperta. Negli altri giorni e'
  ///   neutra: fuori da numeratore e denominatore, non spezza lo streak.
  bool appliesOn(Task t, DateTime day) {
    if (!t.activeOn(day)) return false;
    final trig = resolveTriggerId(t);
    if (trig == null) return true;
    final tt = taskById(trig);
    if (tt == null) return true; // trigger cancellato: non bloccare la task
    return existsOn(tt, day) && taskCounts(tt, day);
  }

  /// Come [appliesOn] ma SENZA richiedere che il trigger sia gia' fatto: la
  /// task e' comunque "in programma" quel giorno. Serve al DENOMINATORE della
  /// percentuale: una codipendente non e' un dovere nuovo che spunta quando
  /// checki il trigger, c'era gia' da inizio giornata, quindi deve contare
  /// fin dall'inizio (checkare il trigger fa salire la %, non scendere).
  bool scheduledOn(Task t, DateTime day) {
    if (!t.activeOn(day)) return false;
    final trig = resolveTriggerId(t);
    if (trig == null) return true;
    final tt = taskById(trig);
    if (tt == null) return true;
    return existsOn(tt, day); // il trigger e' previsto quel giorno (non serve fatto)
  }

  /// Stato della finestra di codipendenza ADESSO (solo per oggi, uso live UI).
  /// Non codipendente -> sempre aperta. Trigger non ancora fatto oggi -> chiusa.
  /// Fatto -> aperta per windowMinutes dal minuto di completamento.
  ({bool open, int? closesAt}) windowNow(Task t) {
    final trig = resolveTriggerId(t);
    if (trig == null) return (open: true, closesAt: null);
    final tt = taskById(trig);
    if (tt == null) return (open: true, closesAt: null);
    final m = doneMinute(trig, Dates.today());
    if (m == null) return (open: false, closesAt: null);
    // Nessun limite: aperta fino a fine giornata (nessuna scadenza mostrata).
    if (t.windowMinutes <= 0) return (open: true, closesAt: null);
    final close = m + t.windowMinutes;
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    return (open: nowMin <= close, closesAt: close);
  }

  /// Il giorno "conta" (streak): complete = fatto; measure = raggiunta la soglia.
  bool taskCounts(Task t, DateTime day) {
    if (!existsOn(t, day)) return false;
    final v = valueOf(t, day);
    if (t.kind == TaskKind.complete) return v > 0;
    if (t.kind == TaskKind.maintenance) return v == 0; // intatta
    if (t.kind == TaskKind.abstinence) return v == 0; // pulita
    return v >= t.target; // measure
  }

  /// Punti attesi completando al target (denominatore della percentuale).
  double expectedAtTarget(Task t) {
    final m = sabusMult(t);
    if (t.kind == TaskKind.complete) return m;
    if (t.kind == TaskKind.maintenance) return m;
    if (t.kind == TaskKind.abstinence) return _bell(derivedStreak(t), t.tau, m);
    return _numBase * m; // number a target: buffato rispetto alla checklist
  }

  /// Punti effettivi del giorno. Sotto soglia = 0; al target = numK*target;
  /// oltre, l'esponenziale accelera. Premia ogni unità (base lineare).
  double taskPoints(Task t, DateTime day) {
    if (!existsOn(t, day)) return 0.0;
    final m = sabusMult(t);
    final v = valueOf(t, day);
    if (t.kind == TaskKind.complete) return v > 0 ? m : 0.0;
    if (t.kind == TaskKind.maintenance) return v == 0 ? m : 0.0;
    if (t.kind == TaskKind.abstinence) {
      return v == 0 ? _bell(derivedStreak(t, asOf: day), t.tau, m) : 0.0;
    }
    if (t.target <= 0) return 0.0;
    return _numberPoints(v, t.target, m, t.level, t.reward);
  }

  /// Streak reale: occorrenze consecutive "contate" dal log, da ieri all'indietro.
  int derivedStreak(Task t, {DateTime? asOf}) {
    var ref = Dates.dayOf(asOf ?? DateTime.now());
    // Task dormiente (fuori scope): lo streak e' congelato al giorno di uscita.
    if (t.dormantSince != null) {
      final dd = Dates.dayOf(t.dormantSince!);
      if (dd.isBefore(ref)) ref = dd;
    }
    final floor = t.streakSince;
    if (isWeekly(t)) {
      var monday = Dates.mondayOf(ref); // settimana corrente
      var weeks = 0;
      for (var i = 0; i < 200; i++) {
        if (floor != null && monday.isBefore(Dates.mondayOf(Dates.dayOf(floor)))) {
          break;
        }
        if (weekHasScheduled(t, monday)) {
          final up = i == 0 ? ref : Dates.addDays(monday, 6);
          if (weekCounted(t, monday, upTo: up)) {
            weeks++;
          } else if (i != 0) {
            break; // settimana passata non riuscita: spezza
          }
          // settimana corrente ancora aperta: in sospeso, non spezza
        }
        monday = Dates.addDays(monday, -7);
      }
      return weeks;
    }
    var day = ref; // parte da OGGI (aggiornamento in tempo reale col check)
    var streak = 0;
    for (var i = 0; i < 400; i++) {
      if (floor != null && day.isBefore(Dates.dayOf(floor))) break;
      // Giorno assente = freeze: neutro, non conta e non spezza (anche oggi:
      // lo streak resta fermo a ieri finche' non interagisci). La grazia
      // "oggi in sospeso" sotto vale per un giorno PRESENTE non ancora chiuso.
      if (!wasPresent(day)) {
        day = Dates.addDays(day, -1);
        continue;
      }
      if (appliesOn(t, day)) {
        if (taskCounts(t, day)) {
          streak++;
        } else {
          // La grazia "oggi in sospeso" vale solo per complete/misura
          // (non ancora fatto). Per mantenimento/astinenza un oggi
          // compromesso e' un fallimento esplicito e spezza subito.
          final todayPending = i == 0 &&
              (t.kind == TaskKind.complete || t.kind == TaskKind.measure) &&
              !windowPassedToday(t);
          if (!todayPending) break;
        }
      }
      day = Dates.addDays(day, -1);
    }
    return streak;
  }

  double dayPoints(DateTime day) {
    var sum = 0.0;
    for (final t in tasksInScope()) {
      sum += taskDayEarned(t, day);
    }
    return sum;
  }

  double expectedPointsFor(DateTime day) {
    var sum = 0.0;
    for (final t in tasksInScope()) {
      sum += taskDayExpected(t, day);
    }
    return sum;
  }

  /// Bonus del giorno (frazione): somma di min(streak,30)*(level+1)*0.02 per streak>=3.
  /// Costante e tetto del bonus giornaliero (evita che superi il piatto).
  static const double bonusK = 0.0025; // era 0.01; ridotto a 1/4
  static const double bonusCap = 0.35; // tetto ASINTOTICO (saturazione dolce)
  static const double bonusHalf = 0.4; // grezzo a cui si raggiunge meta' del tetto

  /// Report testuale (debug) di come nasce il bonus del giorno:
  /// contributo per task + grezzo vs tetto vs applicato.
  String bonusReport(DateTime day) {
    final rows =
        <({String name, int streak, int level, double freq, double contrib})>[];
    var raw = 0.0;
    for (final t in tasksFor(day)) {
      final s = derivedStreak(t, asOf: day);
      if (s < 3) continue;
      final capped = s > 30 ? 30 : s;
      final contrib = capped * (t.level + 1) * bonusK * bonusFreq(t);
      raw += contrib;
      rows.add((name: t.name, streak: s, level: t.level, freq: bonusFreq(t), contrib: contrib));
    }
    rows.sort((a, b) => b.contrib.compareTo(a.contrib));
    final applied = bonusCap * raw / (raw + bonusHalf);
    final buf = StringBuffer()
      ..writeln('Formula per task:')
      ..writeln('  per task: min(streak,30) x (LV+1) x $bonusK x (occorrenze/7)')
      ..writeln('  totale: cap x grezzo / (grezzo + mezza-sat)')
      ..writeln('')
      ..writeln('Grezzo:            ${(raw * 100).toStringAsFixed(0)}%')
      ..writeln('Tetto (asintoto):  ${(bonusCap * 100).toStringAsFixed(0)}%')
      ..writeln('Mezza-saturazione: a grezzo ${(bonusHalf * 100).toStringAsFixed(0)}%')
      ..writeln('Applicato:         ${(applied * 100).toStringAsFixed(0)}%  (saturazione dolce)')
      ..writeln('Task con bonus (streak>=3): ${rows.length}')
      ..writeln('');
    for (final r in rows) {
      buf.writeln('${r.name.padRight(16)}'
          'streak ${r.streak} · LV${r.level} · f${r.freq.toStringAsFixed(2)}  =  +${(r.contrib * 100).toStringAsFixed(1)}%');
    }
    if (rows.isEmpty) buf.writeln('(nessuna task con streak >= 3 oggi)');
    return buf.toString();
  }

  /// Peso del bonus per frequenza: occorrenze previste a settimana / 7.
  /// Settimanale = 1/7; giornaliera su N giorni = N/7.
  double bonusFreq(Task t) => (isWeekly(t) ? 1 : t.days.length) / 7.0;

  double dayBonusFraction(DateTime day) {
    var raw = 0.0;
    for (final t in tasksFor(day)) {
      final s = derivedStreak(t, asOf: day);
      if (s >= 3) {
        final capped = s > 30 ? 30 : s;
        raw += capped * (t.level + 1) * bonusK * bonusFreq(t);
      }
    }
    // Rendimenti decrescenti: saturazione dolce verso bonusCap, mai piatta.
    return bonusCap * raw / (raw + bonusHalf);
  }

  /// Scomposizione del punteggio del giorno: occorrenze, mantenimento (eco), bonus.
  ({double active, double maint, double bonus}) dayBreakdown(DateTime day) {
    var active = 0.0, maint = 0.0;
    for (final t in tasksInScope()) {
      final e = taskDayEarned(t, day);
      if (e <= 0) continue;
      if (t.kind == TaskKind.maintenance || t.kind == TaskKind.abstinence) {
        maint += e; // passivi da task
      } else {
        active += e; // fatto oggi
      }
    }
    final bonus = (active + maint) * dayBonusFraction(day);
    return (active: active, maint: maint, bonus: bonus);
  }

  /// Punti POTENZIALE del giorno = base (fatto + mantenimento), SENZA bonus.
  /// E' la linea di riferimento del grafico: la ruggine la abbassa, il bonus la
  /// supera. null = nessun dato quel giorno.
  double? dayPotentialPoints(DateTime day) {
    if (dayScorePoints(day) == null) return null;
    final b = dayBreakdown(day);
    return b.active + b.maint;
  }

  /// Punti EFFETTIVI del giorno: base tagliata dalla ruggine PIU' il bonus
  /// trattato come la ruggine (scalato dalla salute). A ruggine 0 il bonus e'
  /// pieno e l'effettivo SUPERA il potenziale; con la ruggine il bonus svanisce
  /// e la base viene tagliata. null = nessun dato.
  double? dayEffectivePoints(DateTime day) {
    if (dayScorePoints(day) == null) return null;
    final b = dayBreakdown(day);
    final base = b.active + b.maint;
    final r = Dates.key(day) == Dates.key(Dates.today())
        ? environmentRust()
        : environmentRustAsOf(day);
    final health = (1 - r).clamp(0.0, 1.0);
    return base * rustFactorOn(day) + b.bonus * health;
  }

  /// Percentuale Sabus del giorno = punti*(1+bonus)/attesi*100 (può superare 100).
  /// Punti grezzi (base sigillata) del giorno, per il grafico in modalita'
  /// "punti": congelati nei giorni passati, live oggi. Crescono con gli upgrade
  /// (m = 1 + 0.5*livello), a differenza della percentuale normalizzata.
  double? dayScorePoints(DateTime day) {
    if (expectedPointsFor(day) <= 0) return null;
    final key = Dates.key(day);
    if (key != Dates.key(Dates.today()) && !wasPresent(day)) return null;
    return ledger[key] ?? dayPoints(day);
  }

  /// % "classica" del giorno (bonus inclusi, SENZA ruggine): il potenziale.
  int? dayPercentClassic(DateTime day) => _dayClassicPct(day)?.round();

  double? _dayClassicPct(DateTime day) {
    // Giorno sigillato: percentuale congelata, niente ricalcolo retroattivo.
    final key = Dates.key(day);
    final sealed = ledgerPct[key];
    if (sealed != null) return sealed.toDouble();
    // Giorno passato senza presenza: nessun dato (buco nel grafico), non 0%.
    if (key != Dates.key(Dates.today()) && !wasPresent(day)) return null;
    final exp = expectedPointsFor(day);
    if (exp <= 0) return null;
    final base = ledger[key] ?? dayPoints(day);
    final total = base * (1 + dayBonusFraction(day));
    return total / exp * 100;
  }

  /// % REALE del giorno: come la classica, ma nel giorno vivo la ruggine fa
  /// RESISTENZA (non un tetto netto): piu' ti avvicini al tetto, meno valgono i
  /// punti. Ogni progresso conta ancora, solo meno; ci si avvicina al tetto in
  /// modo asintotico.
  int? dayPercentSabus(DateTime day) {
    final c = _dayClassicPct(day);
    if (c == null) return null;
    if (Dates.key(day) == Dates.key(Dates.today())) return rustReal(c).round();
    return c.round();
  }

  /// Resistenza della ruggine applicata alla % classica. R=0 -> nessun effetto
  /// (reale = classico). La perdita cresce con quanto sali (min(1, classic/100))
  /// e con la ruggine: a 100 il punto vale (1 - rustCutK*R).
  double rustReal(double classic) {
    final r = environmentRust();
    if (r <= 0 || classic <= 0) return classic;
    final climb = (classic / 100).clamp(0.0, 1.0);
    return classic * (1 - rustCutK * r * climb);
  }

  /// Punti che varrebbe una task measure a un dato valore (anteprima guadagno).
  double pointsAtValue(Task t, double v) {
    if (t.kind != TaskKind.measure || t.target <= 0 || v < 0) return 0;
    final m = sabusMult(t);
    return _numberPoints(v, t.target, m, t.level, t.reward);
  }

  /// Valore della campana dell'astinenza in un dato giorno (quanto paga stare puliti).
  double abstinenceRewardOn(Task t, DateTime day) =>
      t.kind == TaskKind.abstinence
          ? _bell(derivedStreak(t, asOf: day), t.tau, sabusMult(t))
          : 0.0;

  /// Serie giornaliera del valore registrato per una task (per il plot dei number).
  /// null sui giorni in cui la task non è prevista.
  List<double?> valueSeries(Task t, List<DateTime> days) => [
        for (final d in days) t.activeOn(d) ? valueOf(t, d) : null,
      ];

  // ---- Ruggine (trascuramento) --------------------------------------------

  /// Peso della task nella salute dell'ambiente: una dura trascurata pesa piu'
  /// di una facile (coerente con lo scoring proporzionale).
  double _rustWeight(Task t) => switch (t.difficulty) {
        Difficulty.easy => 0.8,
        Difficulty.media => 1.0,
        Difficulty.hard => 1.3,
      };

  /// Esito di una occorrenza valutata per la ruggine (stessa logica del
  /// lifecycle): null = giorno non valutato (assente / non esiste / non e'
  /// un'occorrenza), true = riuscita, false = mancata.
  bool? _rustOutcome(Task t, DateTime day) {
    if (t.archived) return null;
    if (!wasPresent(day)) return null; // giorno assente = freeze, neutro
    if (!existsOn(t, day)) return null;
    if (t.kind == TaskKind.abstinence) return taskCounts(t, day);
    if (t.period == DomainPeriod.weekly) {
      if (day.weekday != DateTime.sunday) return null;
      final monday = Dates.mondayOf(day);
      if (!weekHasScheduled(t, monday)) return null;
      return weekCounted(t, monday);
    }
    if (!appliesOn(t, day)) return null;
    return taskCounts(t, day);
  }

  /// Ruggine ricalcolata foldando lo storico recente (fino a IERI), invece di
  /// un accumulatore salvato: niente cold-start, riflette il pattern reale.
  /// Crescita asintotica sui mancati; la riparazione parte SOLO con consistenza
  /// (>= [rustRepairRun] riuscite di fila), cosi' completamenti sparsi non
  /// ripuliscono una task inconsistente da settimane.
  double foldRust(Task t) =>
      foldRustUpTo(t, Dates.addDays(Dates.today(), -1));

  /// Come [foldRust] ma folda fino a [last] INCLUSO: serve a ricostruire la
  /// ruggine com'era a fine di un giorno passato (grafico retroattivo).
  double foldRustUpTo(Task t, DateTime last) {
    var day = Dates.addDays(last, -rustWindowDays);
    // Àncora del level down: il fold riparte da capo da qui (foglio pulito).
    final anchor = t.rustSince;
    if (anchor != null && Dates.dayOf(anchor).isAfter(day)) {
      day = Dates.dayOf(anchor);
    }
    var r = 0.0;
    var run = 0;
    for (var i = 0; i <= rustWindowDays && !day.isAfter(last); i++) {
      final o = _rustOutcome(t, day);
      if (o != null) {
        if (o) {
          run++;
          if (run >= rustRepairRun) r = (r - rustRepairK).clamp(0.0, 1.0);
        } else {
          run = 0;
          r = (r + (1 - r) * rustGrowK).clamp(0.0, 1.0);
        }
      }
      day = Dates.addDays(day, 1);
    }
    return r;
  }

  /// Ruggine effettiva di oggi: la base salvata (foldata fino a ieri dal
  /// lifecycle) piu' l'aggiustamento del giorno vivo. Una finestra passata a
  /// vuoto oggi la fa gia' salire; un completamento isolato oggi NON la ripara
  /// (serve consistenza: ci pensa il fold alla chiusura del giorno).
  double derivedRust(Task t) {
    var r = t.rust;
    final today = Dates.today();
    if (wasPresent(today) &&
        appliesOn(t, today) &&
        !taskCounts(t, today) &&
        windowPassedToday(t)) {
      r = r + (1 - r) * rustGrowK;
    }
    return r.clamp(0.0, 1.0);
  }

  double taskHealth(Task t) => 1 - derivedRust(t);

  /// Ruggine dell'ambiente attivo [0,1]: soft-OR pesato (tutte le task devono
  /// stare in salute; una dura marcia pesa di piu'). Solo task in scope e non
  /// archiviate.
  double environmentRust() {
    var healthProd = 1.0;
    for (final t in tasksInScope()) {
      if (t.archived) continue;
      final e = (derivedRust(t) * _rustWeight(t)).clamp(0.0, 1.0);
      if (e <= 0) continue;
      healthProd *= (1 - e);
    }
    return (1 - healthProd).clamp(0.0, 1.0);
  }

  /// Ruggine dell'ambiente COM'ERA a fine giorno [d] (ricostruzione storica per
  /// il grafico retroattivo). Lo scope e' quello ATTUALE: la membership storica
  /// (core/luoghi) non e' registrata, quindi e' un'approssimazione fedele per il
  /// trend ma non una ricostruzione storica al 100%.
  double environmentRustAsOf(DateTime d) {
    var healthProd = 1.0;
    for (final t in tasksInScope()) {
      if (t.archived) continue;
      if (!existsOn(t, d)) continue; // non esisteva ancora quel giorno
      final e = (foldRustUpTo(t, d) * _rustWeight(t)).clamp(0.0, 1.0);
      if (e <= 0) continue;
      healthProd *= (1 - e);
    }
    return (1 - healthProd).clamp(0.0, 1.0);
  }

  /// Salute dell'ambiente = massimo % raggiungibile oggi con la ruggine
  /// attuale. A completamento pieno (classic 100) il punteggio effettivo arriva
  /// esattamente qui, quindi la tacca sull'anello e la barra salute mostrano
  /// questo stesso numero. 100 = ambiente sano; scende con la ruggine.
  double reachPct() => reachPctOn(Dates.today());

  double reachPctOn(DateTime d) {
    final r = Dates.key(d) == Dates.key(Dates.today())
        ? environmentRust()
        : environmentRustAsOf(d);
    return ((1 - rustCutK * r) * 100).clamp(0.0, 100.0);
  }

  /// Fattore di resistenza dei punti di un giorno: effettivo = potenziale *
  /// fattore (1 = nessun taglio). Per OGGI usa la ruggine viva (coerente con
  /// l'anello); per i giorni passati la ricostruisce da [environmentRustAsOf].
  double rustFactorOn(DateTime d) {
    final classic = _dayClassicPct(d);
    if (classic == null || classic <= 0) return 1.0;
    final r = Dates.key(d) == Dates.key(Dates.today())
        ? environmentRust()
        : environmentRustAsOf(d);
    if (r <= 0) return 1.0;
    final climb = (classic / 100).clamp(0.0, 1.0);
    return 1 - rustCutK * r * climb;
  }

  /// Completamenti costanti che restano per ripulire la ruggine di una task
  /// (riparazione lineare). 0 = sana.
  int rustRepairsLeft(Task t) {
    final r = derivedRust(t);
    if (r <= 0) return 0;
    // La riparazione parte solo dopo [rustRepairRun] riuscite di fila: conta
    // anche i completamenti di "innesco" che non riparano ancora.
    return (rustRepairRun - 1) + (r / rustRepairK).ceil();
  }

  /// Task in scope arrugginite, dalla piu' marcia. [min] = soglia per comparire.
  List<Task> rustyInScope({double min = 0.05}) {
    final out = tasksInScope()
        .where((t) => !t.archived && derivedRust(t) > min)
        .toList();
    out.sort((a, b) => derivedRust(b).compareTo(derivedRust(a)));
    return out;
  }
}
