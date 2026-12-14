import 'dart:math' as math;

import '../data/dates.dart';

// Sistema degli Obiettivi: modelli e matematica pura (nessuno stato dell'app).
// Specifica: docs/obiettivi.md (sezioni 3-6, 16, 17, 20).

/// Come si legge il valore di un obiettivo (spec 4).
/// - consistency: il risultato e' il comportamento mantenuto (identitari,
///   astinenze). Il valore puo' scendere.
/// - milestone: il risultato, una volta ottenuto, resta (traguardo).
enum GoalEval { consistency, milestone }

/// Famiglia dell'obiettivo: decide la fonte del valore (spec 3.3, 5).
enum GoalFamily {
  /// Risultato misurato da una task valore (massimo, rilevazione, eventi).
  result,

  /// Identitario: valore = crescita dell'albero di task (livelli e salute).
  identity,

  /// Astinenza: valore = streak della task boostata.
  abstinence,
}

/// Forma della curva attesa (spec 6.2).
enum GoalCurve { linear, saturating, accelerating, sCurve, steps }

enum GoalStatus { active, paused, reached }

/// Come la task valore diventa il valore dell'obiettivo (spec 5).
enum ValueMode {
  /// Massimo di una prestazione (es. la corsa piu' lunga).
  maxOfTask,

  /// Ultima rilevazione di uno stato (peso, saldo), media dell'ultima
  /// settimana se le rilevazioni sono piu' fitte.
  reading,

  /// Somma degli eventi registrati (esami superati).
  eventCount,

  /// Albero (identitari): frazione dei livelli conquistati.
  tree,

  /// Streak dell'astinenza.
  streak,
}

/// Un passo raggiunto: non si tocca piu' (spec 6.3).
class ReachedStep {
  const ReachedStep({required this.value, required this.day});
  final double value;
  final String day; // dataKey

  Map<String, dynamic> toJson() => {'value': value, 'day': day};
  factory ReachedStep.fromJson(Map<String, dynamic> j) => ReachedStep(
      value: (j['value'] as num).toDouble(), day: j['day'] as String);
}

/// Un passo della roadmap: valore e scadenza (giorni attivi dalla partenza).
class GoalStep {
  const GoalStep({required this.value, required this.atDay, this.reachedOn});
  final double value;
  final double atDay;
  final String? reachedOn;
  bool get reached => reachedOn != null;
}

class Goal {
  const Goal({
    required this.id,
    required this.templateId,
    required this.name,
    required this.family,
    required this.eval,
    required this.curve,
    required this.valueMode,
    required this.start,
    required this.target,
    required this.unit,
    required this.createdOn,
    required this.horizonDays,
    required this.initialHorizonDays,
    this.valueTaskId,
    this.granularity = 1,
    this.reached = const [],
    this.status = GoalStatus.active,
    this.reachedOn,
    this.fitWeek = '',
  });

  final String id;

  /// Modello del catalogo (lib/data/goal_catalog.dart).
  final String templateId;
  final String name;
  final GoalFamily family;
  final GoalEval eval;
  final GoalCurve curve;
  final ValueMode valueMode;

  /// V0 e V1. Per identitari 0..1 (frazione dell'albero), per astinenze in giorni.
  final double start;
  final double target;
  final String unit;
  final DateTime createdOn;

  /// T: durata stimata in giorni ATTIVI (le pause non contano), ricalcolata
  /// sul ritmo reale (spec 6.3).
  final double horizonDays;

  /// T0: la stima di partenza, per mostrare quanto si e' spostata.
  final double initialHorizonDays;

  /// Task da cui si legge il valore (null per gli identitari).
  final String? valueTaskId;

  /// Arrotondamento leggibile dei passi (0,5 kg, 50 euro, 1 esame...).
  final double granularity;
  final List<ReachedStep> reached;
  final GoalStatus status;

  /// Giorno in cui l'arrivo e' stato raggiunto (poi mantenimento, spec 18).
  final String? reachedOn;

  /// Settimana (lunedi', dataKey) dell'ultimo ricalcolo del ritmo.
  final String fitWeek;

  /// Pack id delle task dell'albero: le task di un obiettivo sono task "di
  /// pack" con questo id, cosi' riusano scope, sospensione e upgrade
  /// pre-scriptati dei pack (spec 8).
  String get packId => goalPackId(templateId);

  bool get descending => target < start;

  Goal copyWith({
    String? name,
    double? start,
    double? target,
    double? horizonDays,
    String? valueTaskId,
    List<ReachedStep>? reached,
    GoalStatus? status,
    String? reachedOn,
    bool clearReachedOn = false,
    String? fitWeek,
  }) =>
      Goal(
        id: id,
        templateId: templateId,
        name: name ?? this.name,
        family: family,
        eval: eval,
        curve: curve,
        valueMode: valueMode,
        start: start ?? this.start,
        target: target ?? this.target,
        unit: unit,
        createdOn: createdOn,
        horizonDays: horizonDays ?? this.horizonDays,
        initialHorizonDays: initialHorizonDays,
        valueTaskId: valueTaskId ?? this.valueTaskId,
        granularity: granularity,
        reached: reached ?? this.reached,
        status: status ?? this.status,
        reachedOn: clearReachedOn ? null : (reachedOn ?? this.reachedOn),
        fitWeek: fitWeek ?? this.fitWeek,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'templateId': templateId,
        'name': name,
        'family': family.name,
        'eval': eval.name,
        'curve': curve.name,
        'valueMode': valueMode.name,
        'start': start,
        'target': target,
        'unit': unit,
        'createdOn': createdOn.toIso8601String(),
        'horizonDays': horizonDays,
        'initialHorizonDays': initialHorizonDays,
        'valueTaskId': valueTaskId,
        'granularity': granularity,
        'reached': reached.map((r) => r.toJson()).toList(),
        'status': status.name,
        'reachedOn': reachedOn,
        'fitWeek': fitWeek,
      };

  factory Goal.fromJson(Map<String, dynamic> j) {
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) =>
        values.firstWhere((v) => v.name == name, orElse: () => fallback);
    final h = (j['horizonDays'] as num?)?.toDouble() ?? 90;
    return Goal(
      id: j['id'] as String,
      templateId: j['templateId'] as String,
      name: j['name'] as String? ?? '',
      family: pick(GoalFamily.values, j['family'], GoalFamily.result),
      eval: pick(GoalEval.values, j['eval'], GoalEval.milestone),
      curve: pick(GoalCurve.values, j['curve'], GoalCurve.linear),
      valueMode: pick(ValueMode.values, j['valueMode'], ValueMode.maxOfTask),
      start: (j['start'] as num?)?.toDouble() ?? 0,
      target: (j['target'] as num?)?.toDouble() ?? 1,
      unit: j['unit'] as String? ?? '',
      createdOn: DateTime.parse(j['createdOn'] as String),
      horizonDays: h,
      initialHorizonDays: (j['initialHorizonDays'] as num?)?.toDouble() ?? h,
      valueTaskId: j['valueTaskId'] as String?,
      granularity: (j['granularity'] as num?)?.toDouble() ?? 1,
      reached: (j['reached'] as List<dynamic>? ?? const [])
          .map((e) => ReachedStep.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      status: pick(GoalStatus.values, j['status'], GoalStatus.active),
      reachedOn: j['reachedOn'] as String?,
      fitWeek: j['fitWeek'] as String? ?? '',
    );
  }
}

String goalPackId(String templateId) => 'goal:$templateId';
bool isGoalPackId(String? packId) => packId != null && packId.startsWith('goal:');

/// Intervallo di pausa dell'app (spec 16). [to] null = pausa manuale in corso.
class AppPause {
  const AppPause({
    required this.from,
    this.to,
    this.manual = false,
    this.acknowledged = false,
  });

  final String from; // dataKey, incluso
  final String? to; // dataKey, incluso; null = ancora in pausa
  final bool manual;

  /// L'utente ha gia' visto il "Bentornato" per questa pausa.
  final bool acknowledged;

  bool contains(String dayKey) =>
      dayKey.compareTo(from) >= 0 && (to == null || dayKey.compareTo(to!) <= 0);

  AppPause copyWith({String? to, bool? acknowledged}) => AppPause(
        from: from,
        to: to ?? this.to,
        manual: manual,
        acknowledged: acknowledged ?? this.acknowledged,
      );

  Map<String, dynamic> toJson() =>
      {'from': from, 'to': to, 'manual': manual, 'ack': acknowledged};

  factory AppPause.fromJson(Map<String, dynamic> j) => AppPause(
        from: j['from'] as String,
        to: j['to'] as String?,
        manual: j['manual'] == true,
        acknowledged: j['ack'] == true,
      );
}

// ---------------------------------------------------------------------------
// Curve (spec 6.2)
// ---------------------------------------------------------------------------

/// Curvatura k (tarabile).
const double curveK = 3.0;

/// Gradini della curva a gradini.
const int curveSteps = 4;

/// Frazione di avanzamento f(u) in [0,1], u = t/T in [0,1].
double curveFraction(GoalCurve c, double u) {
  final x = u.clamp(0.0, 1.0);
  switch (c) {
    case GoalCurve.linear:
      return x;
    case GoalCurve.saturating:
      return (1 - math.exp(-curveK * x)) / (1 - math.exp(-curveK));
    case GoalCurve.accelerating:
      return (math.exp(curveK * x) - 1) / (math.exp(curveK) - 1);
    case GoalCurve.sCurve:
      double l(double v) => 1 / (1 + math.exp(-2 * curveK * (v - 0.5)));
      final lo = l(0), hi = l(1);
      return (l(x) - lo) / (hi - lo);
    case GoalCurve.steps:
      // Scalino all'inizio di ogni tratto, poi plateau di consolidamento.
      if (x >= 1) return 1;
      return ((x * curveSteps).floor() + 1) / curveSteps;
  }
}

/// Valore atteso al giorno attivo [t] (spec 6.2).
double expectedValue(Goal g, double t) =>
    g.start + (g.target - g.start) * curveFraction(g.curve, t / g.horizonDays);

// ---------------------------------------------------------------------------
// Passi (spec 6.3)
// ---------------------------------------------------------------------------

/// Durata massima di un passo, in giorni (tarabile).
const double stepMaxDays = 30;

double roundTo(double v, double g) => g <= 0 ? v : (v / g).round() * g;

/// Roadmap: passi raggiunti (intoccabili) + passi futuri ricavati dalla curva
/// con durata <= [stepMaxDays]. Se il ritmo rallenta, T cresce e i passi
/// futuri aumentano di numero; quelli raggiunti restano.
List<GoalStep> roadmap(Goal g) {
  final steps = <GoalStep>[
    for (final r in g.reached)
      GoalStep(value: r.value, atDay: 0, reachedOn: r.day),
  ];
  final n = math.max(1, (g.horizonDays / stepMaxDays).ceil());
  final last = g.reached.isEmpty ? g.start : g.reached.last.value;
  final dir = g.descending ? -1.0 : 1.0;
  for (var i = 1; i <= n; i++) {
    final t = i * g.horizonDays / n;
    final v = i == n ? g.target : roundTo(expectedValue(g, t), g.granularity);
    // L'arrivo resta all'ultimo passo, anche se un arrotondamento lo anticipa.
    if (i < n && v == g.target) continue;
    // Solo passi oltre l'ultimo raggiunto, nella direzione dell'obiettivo.
    if ((v - last) * dir <= 0) continue;
    if (steps.isNotEmpty && !steps.last.reached && steps.last.value == v) {
      continue; // arrotondamento: due passi uguali diventano uno
    }
    steps.add(GoalStep(value: v, atDay: t));
  }
  return steps;
}

/// Il valore [v] ha raggiunto [step] nella direzione dell'obiettivo?
bool passes(Goal g, double v, double step) =>
    g.descending ? v <= step : v >= step;

// ---------------------------------------------------------------------------
// Adattamento al ritmo reale (spec 6.3, 6.4)
// ---------------------------------------------------------------------------

const int fitMinObservations = 3;
const double fitMinSpanDays = 21;
const double fitAlpha = 0.5;
const double fitMaxChange = 0.3;

/// Stima T dalle osservazioni (giorno attivo, valore) con un fit ai minimi
/// quadrati della sola scala temporale (forma e k fissi). Null se i dati non
/// bastano. La smussatura e il tetto del +-30% sono in [adaptHorizon].
double? fitHorizon(Goal g, List<({double t, double v})> obs) {
  if (obs.length < fitMinObservations) return null;
  final span = obs.map((o) => o.t).reduce(math.max) -
      obs.map((o) => o.t).reduce(math.min);
  if (span < fitMinSpanDays) return null;
  if (g.target == g.start) return null;
  double err(double T) {
    var s = 0.0;
    for (final o in obs) {
      final e = g.start +
          (g.target - g.start) * curveFraction(g.curve, o.t / T) -
          o.v;
      s += e * e;
    }
    return s;
  }

  final lo = g.horizonDays * 0.2, hi = g.horizonDays * 6;
  var best = g.horizonDays;
  var bestErr = double.infinity;
  for (var i = 0; i <= 240; i++) {
    final T = lo * math.pow(hi / lo, i / 240).toDouble();
    final e = err(T);
    if (e < bestErr) {
      bestErr = e;
      best = T;
    }
  }
  return best;
}

/// Nuovo T: smussato (alpha) e con variazione massima del 30% per ricalcolo.
/// Accorciare e' possibile solo coi dati (la stima di partenza e' prudente).
double adaptHorizon(double current, double fitted) {
  final next = current + fitAlpha * (fitted - current);
  final lo = current * (1 - fitMaxChange), hi = current * (1 + fitMaxChange);
  return next.clamp(lo, hi).toDouble();
}

// ---------------------------------------------------------------------------
// Pause (spec 16)
// ---------------------------------------------------------------------------

/// Giorni consecutivi di assenza che aprono una pausa (tarabile).
const int pauseAbsenceDays = 3;

/// Presenza vuota: finestra e quota minima di occorrenze registrate.
const int pauseEmptyWindow = 7;
const double pauseEmptyShare = 0.2;

/// Giorni ATTIVI tra [from] e [to] (escluso [to]), saltando quelli in pausa.
double activeDaysBetween(
    DateTime from, DateTime to, bool Function(String dayKey) paused) {
  var d = Dates.dayOf(from);
  final end = Dates.dayOf(to);
  var n = 0;
  for (var i = 0; i < 3000 && d.isBefore(end); i++) {
    if (!paused(Dates.key(d))) n++;
    d = Dates.addDays(d, 1);
  }
  return n.toDouble();
}

/// Correlazione di Pearson (benchmark, spec 14). Null se non calcolabile.
double? pearson(List<double> a, List<double> b) {
  final n = math.min(a.length, b.length);
  if (n < 3) return null;
  final ma = a.take(n).reduce((x, y) => x + y) / n;
  final mb = b.take(n).reduce((x, y) => x + y) / n;
  var cov = 0.0, va = 0.0, vb = 0.0;
  for (var i = 0; i < n; i++) {
    cov += (a[i] - ma) * (b[i] - mb);
    va += (a[i] - ma) * (a[i] - ma);
    vb += (b[i] - mb) * (b[i] - mb);
  }
  if (va == 0 || vb == 0) return null;
  return cov / math.sqrt(va * vb);
}
