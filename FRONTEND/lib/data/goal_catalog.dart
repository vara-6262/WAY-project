import '../models/goals.dart';
import '../models/models.dart';
import 'packs.dart';

// Catalogo iniziale degli obiettivi (docs/obiettivi.md, sezione 19).
// Ogni modello porta il suo albero di task (spec 7): un blueprint come i pack,
// con task pre-generate, upgrade gia' programmati e rami che si sbloccano con
// i level up (PackUpgrade.unlocks).

const _all = [0, 1, 2, 3, 4, 5, 6];
const _weekdays = [0, 1, 2, 3, 4];

class GoalTemplate {
  const GoalTemplate({
    required this.id,
    required this.category,
    required this.name,
    required this.description,
    required this.family,
    required this.curve,
    required this.valueMode,
    required this.unit,
    required this.seeds,
    this.valueSeedKey,
    this.granularity = 1,
    this.defaultStart = 0,
    this.defaultTarget = 1,
    this.pacePerMonth = 1,
    this.identityDays = 120,
    this.askName = false,
    this.iconKey = 'target',
  });

  final String id;
  final LT category;
  final LT name;
  final LT description;
  final GoalFamily family;
  final GoalCurve curve;
  final ValueMode valueMode;
  final LT unit;
  final double granularity;
  final double defaultStart;
  final double defaultTarget;

  /// Ritmo PRUDENTE di partenza (unita' ogni 30 giorni): da qui nasce T0,
  /// poi solo i dati reali possono accorciarlo (spec 6.4).
  final double pacePerMonth;

  /// T0 degli identitari (giorni).
  final int identityDays;

  /// Il nome lo sceglie l'utente (es. "Smettere di ...").
  final bool askName;
  final String iconKey;

  /// Seed che fa da task valore (spec 5). null per gli identitari.
  final String? valueSeedKey;
  final List<TaskSeed> seeds;

  GoalEval get eval => family == GoalFamily.result
      ? GoalEval.milestone
      : GoalEval.consistency;

  /// Blueprint dell'albero, con id 'goal:<id>'.
  HabitPack get tree => HabitPack(
        id: goalPackId(id),
        name: name,
        iconKey: iconKey,
        description: description,
        seeds: seeds,
      );

  /// T0: stima di partenza dichiaratamente imprecisa (spec 6.1).
  double initialHorizon(double start, double target) {
    switch (family) {
      case GoalFamily.identity:
        return identityDays.toDouble();
      case GoalFamily.abstinence:
        return target; // la campana chiude a ~3 tau
      case GoalFamily.result:
        final dist = (target - start).abs();
        final months = pacePerMonth <= 0 ? 3 : dist / pacePerMonth;
        return (months * 30).clamp(30, 1500).toDouble();
    }
  }
}

LT _l(String it, String en) => LT(it, en);

PackUpgrade _up(String it, String en,
        {List<LT>? req,
        double? target,
        List<int>? days,
        List<String> unlocks = const []}) =>
    PackUpgrade(
      note: LT(it, en),
      requirements: req,
      target: target,
      days: days,
      unlocks: unlocks,
    );

final List<GoalTemplate> goalTemplates = [
  // ------------------------------------------------------------ RISULTATI
  GoalTemplate(
    id: 'exams',
    category: _l('Studio', 'Study'),
    name: _l('Esami superati', 'Exams passed'),
    description: _l(
        'Il risultato sono gli esami superati. Lo studio è la task che li '
            'produce: le ore non fanno avanzare l’obiettivo, un esame sì.',
        'The result is exams passed. Studying is the task that produces them: '
            'hours don’t move the goal, an exam does.'),
    family: GoalFamily.result,
    curve: GoalCurve.linear,
    valueMode: ValueMode.eventCount,
    unit: _l('esami', 'exams'),
    granularity: 1,
    defaultStart: 0,
    defaultTarget: 5,
    pacePerMonth: 0.7,
    iconKey: 'study',
    valueSeedKey: 'exam',
    seeds: [
      TaskSeed(
        localKey: 'exam',
        name: _l('Esame superato', 'Exam passed'),
        iconKey: 'trophy',
        kind: TaskKind.measure,
        boost: TaskBoost.event,
        days: const [],
        role: _l('Registra ogni esame superato: è il valore dell’obiettivo.',
            'Log every exam passed: it is the goal’s value.'),
      ),
      TaskSeed(
        localKey: 'study',
        name: _l('Sessione di studio', 'Study session'),
        iconKey: 'study',
        kind: TaskKind.measure,
        target: 1,
        days: _weekdays,
        start: 8,
        end: 20,
        role: _l('La radice: ore di studio di qualità.',
            'The root: hours of quality study.'),
        criteria: [_l('Telefono in un’altra stanza', 'Phone in another room')],
        upgrades: [
          _up('Da 1 a 2 ore.', 'From 1 to 2 hours.', target: 2),
          _up('Aggiungi il ripasso del giorno prima.',
              'Add a review of the day before.',
              unlocks: ['review']),
          _up('Da 2 a 3 ore.', 'From 2 to 3 hours.', target: 3),
        ],
      ),
      TaskSeed(
        localKey: 'review',
        root: false,
        name: _l('Ripasso di 15 minuti', '15-minute review'),
        iconKey: 'book',
        kind: TaskKind.complete,
        days: _weekdays,
        start: 8,
        end: 22,
        role: _l('Ramo: fissa quello che hai studiato.',
            'Branch: locks in what you studied.'),
        upgrades: [
          _up('Ripasso a voce, senza appunti.', 'Review out loud, no notes.',
              req: [_l('Senza guardare gli appunti', 'Without looking at notes')]),
        ],
      ),
    ],
  ),
  GoalTemplate(
    id: 'run',
    category: _l('Corsa', 'Running'),
    name: _l('Correre X km di fila', 'Run X km non-stop'),
    description: _l(
        'Il valore è la corsa più lunga che hai fatto. La curva è saturante: '
            'all’inizio cresci in fretta, poi più piano.',
        'The value is your longest run. The curve saturates: fast at first, '
            'then slower.'),
    family: GoalFamily.result,
    curve: GoalCurve.saturating,
    valueMode: ValueMode.maxOfTask,
    unit: _l('km', 'km'),
    granularity: 0.5,
    defaultStart: 2,
    defaultTarget: 10,
    pacePerMonth: 1.5,
    iconKey: 'run',
    valueSeedKey: 'run',
    seeds: [
      TaskSeed(
        localKey: 'run',
        name: _l('Corsa', 'Run'),
        iconKey: 'run',
        kind: TaskKind.measure,
        target: 2,
        days: const [1, 3, 5],
        start: 6,
        end: 21,
        role: _l('La radice: registra i km di ogni uscita.',
            'The root: log the km of each run.'),
        upgrades: [
          _up('Da 2 a 3 km.', 'From 2 to 3 km.', target: 3),
          _up('Aggiungi lo stretching dopo la corsa.',
              'Add stretching after the run.',
              unlocks: ['stretch']),
          _up('Da 3 a 5 km.', 'From 3 to 5 km.', target: 5),
        ],
      ),
      TaskSeed(
        localKey: 'stretch',
        root: false,
        name: _l('Stretching', 'Stretching'),
        iconKey: 'stretch',
        kind: TaskKind.complete,
        days: const [1, 3, 5],
        start: 6,
        end: 22,
        role: _l('Ramo: recupero dopo la corsa.', 'Branch: recovery after running.'),
      ),
    ],
  ),
  GoalTemplate(
    id: 'weight',
    category: _l('Corpo', 'Body'),
    name: _l('Peso', 'Weight'),
    description: _l(
        'Il valore è la rilevazione del weekend. Nessuna dieta: WAY segue i '
            'numeri, non sostituisce un professionista.',
        'The value is the weekend reading. No diet: WAY follows the numbers, '
            'it doesn’t replace a professional.'),
    family: GoalFamily.result,
    curve: GoalCurve.saturating,
    valueMode: ValueMode.reading,
    unit: _l('kg', 'kg'),
    granularity: 0.5,
    defaultStart: 80,
    defaultTarget: 75,
    pacePerMonth: 1.5,
    iconKey: 'weight',
    valueSeedKey: 'weigh',
    seeds: [
      TaskSeed(
        localKey: 'weigh',
        name: _l('Rilevazione peso', 'Weight reading'),
        iconKey: 'weight',
        kind: TaskKind.measure,
        boost: TaskBoost.reading,
        days: const [],
        role: _l('Una misura a settimana, nel weekend.',
            'One reading a week, at the weekend.'),
      ),
      TaskSeed(
        localKey: 'walk',
        name: _l('Camminata di 20 minuti', '20-minute walk'),
        iconKey: 'walk',
        kind: TaskKind.complete,
        days: _all,
        start: 6,
        end: 22,
        role: _l('Supporto generico, non un allenamento.',
            'Generic support, not a workout.'),
        upgrades: [
          _up('Da 20 a 30 minuti.', 'From 20 to 30 minutes.',
              req: [_l('30 minuti', '30 minutes')]),
        ],
      ),
    ],
  ),
  GoalTemplate(
    id: 'savings',
    category: _l('Soldi', 'Money'),
    name: _l('Risparmio', 'Savings'),
    description: _l(
        'Il valore è il saldo che registri nel weekend. Curva lineare: '
            'una quota fissa ogni mese.',
        'The value is the balance you log at the weekend. Linear curve: a '
            'fixed share every month.'),
    family: GoalFamily.result,
    curve: GoalCurve.linear,
    valueMode: ValueMode.reading,
    unit: _l('€', '€'),
    granularity: 50,
    defaultStart: 0,
    defaultTarget: 3000,
    pacePerMonth: 200,
    iconKey: 'savings',
    valueSeedKey: 'balance',
    seeds: [
      TaskSeed(
        localKey: 'balance',
        name: _l('Rilevazione saldo', 'Balance reading'),
        iconKey: 'savings',
        kind: TaskKind.measure,
        boost: TaskBoost.reading,
        days: const [],
        role: _l('Il saldo messo da parte, una volta a settimana.',
            'Your saved balance, once a week.'),
      ),
      TaskSeed(
        localKey: 'nospend',
        name: _l('Niente spese d’impulso', 'No impulse spending'),
        iconKey: 'money',
        kind: TaskKind.maintenance,
        days: _all,
        start: 0,
        end: 23,
        role: _l('Supporto: segnala solo se cedi.', 'Support: flag only if you give in.'),
        criteria: [_l('Nessun acquisto non previsto', 'No unplanned purchase')],
      ),
    ],
  ),
  // ------------------------------------------------------------ IDENTITARI
  GoalTemplate(
    id: 'tidy',
    category: _l('Ordine', 'Tidiness'),
    name: _l('Essere ordinato', 'Be tidy'),
    description: _l(
        'Parti dal letto rifatto. Ogni level up fa crescere un ramo nuovo: '
            'l’obiettivo è completo quando tutto l’albero è al massimo.',
        'Start from a made bed. Each level up grows a new branch: the goal is '
            'complete when the whole tree is maxed out.'),
    family: GoalFamily.identity,
    curve: GoalCurve.linear,
    valueMode: ValueMode.tree,
    unit: _l('%', '%'),
    identityDays: 120,
    iconKey: 'clean',
    seeds: [
      TaskSeed(
        localKey: 'bed',
        name: _l('Letto rifatto', 'Bed made'),
        iconKey: 'home',
        kind: TaskKind.complete,
        days: _all,
        start: 6,
        end: 11,
        role: _l('La radice dell’albero.', 'The root of the tree.'),
        upgrades: [
          _up('Entro 30 minuti dal risveglio.', 'Within 30 minutes of waking.',
              req: [_l('Entro 30 minuti dal risveglio', 'Within 30 minutes of waking')],
              unlocks: ['clothes']),
          _up('Aggiungi la scrivania sgombra a fine giornata.',
              'Add a clear desk at the end of the day.',
              unlocks: ['desk']),
        ],
      ),
      TaskSeed(
        localKey: 'clothes',
        root: false,
        name: _l('Niente vestiti per terra', 'No clothes on the floor'),
        iconKey: 'laundry',
        kind: TaskKind.maintenance,
        days: _all,
        start: 0,
        end: 23,
        role: _l('Ramo: segnala solo se succede.', 'Branch: flag only if it happens.'),
        criteria: [_l('Vestiti al loro posto la sera', 'Clothes put away at night')],
        upgrades: [
          _up('Aggiungi il riordino settimanale.', 'Add a weekly tidy-up.',
              unlocks: ['weekly']),
        ],
      ),
      TaskSeed(
        localKey: 'desk',
        root: false,
        name: _l('Scrivania sgombra', 'Clear desk'),
        iconKey: 'work',
        kind: TaskKind.complete,
        days: _weekdays,
        start: 17,
        end: 23,
        role: _l('Ramo: chiudi la giornata in ordine.', 'Branch: close the day tidy.'),
      ),
      TaskSeed(
        localKey: 'weekly',
        root: false,
        name: _l('Riordino di 10 minuti', '10-minute tidy-up'),
        iconKey: 'clean',
        kind: TaskKind.complete,
        days: const [5, 6],
        start: 9,
        end: 21,
        role: _l('Ramo: una volta a settimana.', 'Branch: once a week.'),
      ),
    ],
  ),
  GoalTemplate(
    id: 'student',
    category: _l('Studio', 'Study'),
    name: _l('Studente costante', 'Consistent student'),
    description: _l(
        'Per chi vuole lavorare sulla costanza di studio in sé: il risultato è '
            'il comportamento mantenuto.',
        'For working on study consistency itself: the result is the habit kept.'),
    family: GoalFamily.identity,
    curve: GoalCurve.linear,
    valueMode: ValueMode.tree,
    unit: _l('%', '%'),
    identityDays: 120,
    iconKey: 'study',
    seeds: [
      TaskSeed(
        localKey: 'am',
        name: _l('Sessione di studio mattina', 'Morning study session'),
        iconKey: 'study',
        kind: TaskKind.measure,
        target: 1,
        days: _weekdays,
        start: 8,
        end: 13,
        role: _l('La radice: una sessione al giorno.', 'The root: one session a day.'),
        upgrades: [
          _up('Da 1 a 2 sessioni.', 'From 1 to 2 sessions.', target: 2),
          _up('Aggiungi la sessione del pomeriggio.',
              'Add the afternoon session.',
              unlocks: ['pm']),
        ],
      ),
      TaskSeed(
        localKey: 'pm',
        root: false,
        name: _l('Sessione di studio pomeriggio', 'Afternoon study session'),
        iconKey: 'focus',
        kind: TaskKind.measure,
        target: 1,
        days: _weekdays,
        start: 14,
        end: 20,
        role: _l('Ramo: la seconda sessione.', 'Branch: the second session.'),
        upgrades: [
          _up('Da 1 a 2 sessioni.', 'From 1 to 2 sessions.', target: 2),
        ],
      ),
    ],
  ),
  GoalTemplate(
    id: 'detox',
    category: _l('Digital detox', 'Digital detox'),
    name: _l('Telefono fuori dalla camera', 'Phone out of the bedroom'),
    description: _l(
        'Parti da un mantenimento: la notte il telefono dorme fuori. Poi i '
            'social a orari.',
        'Start with a maintenance task: at night the phone sleeps outside. '
            'Then social media at set times.'),
    family: GoalFamily.identity,
    curve: GoalCurve.linear,
    valueMode: ValueMode.tree,
    unit: _l('%', '%'),
    identityDays: 90,
    iconKey: 'nophone',
    seeds: [
      TaskSeed(
        localKey: 'phone',
        name: _l('Telefono fuori dalla camera', 'Phone out of the bedroom'),
        iconKey: 'nophone',
        kind: TaskKind.maintenance,
        days: _all,
        start: 0,
        end: 23,
        role: _l('La radice: segnala solo se lo porti a letto.',
            'The root: flag only if you take it to bed.'),
        criteria: [_l('Il telefono dorme fuori', 'The phone sleeps outside')],
        upgrades: [
          _up('Aggiungi i social a orari.', 'Add social media at set times.',
              unlocks: ['social_hours']),
        ],
      ),
      TaskSeed(
        localKey: 'social_hours',
        root: false,
        name: _l('Social solo a orari', 'Social media at set times'),
        iconKey: 'nophone',
        kind: TaskKind.maintenance,
        days: _all,
        start: 0,
        end: 23,
        role: _l('Ramo: fuori dagli orari, niente social.',
            'Branch: outside the set times, no social media.'),
        criteria: [_l('Social solo nelle fasce scelte', 'Social only in the chosen slots')],
      ),
    ],
  ),
  GoalTemplate(
    id: 'social',
    category: _l('Vita sociale', 'Social life'),
    name: _l('Presenza nelle uscite', 'Present when out'),
    description: _l(
        'Segni "sono uscito" solo quando succede. I mantenimenti si valutano '
            'solo in quei giorni: un mese senza uscite non vale come un mese perfetto.',
        'Mark "I went out" only when it happens. Maintenance tasks are judged '
            'only on those days: a month without going out is not a perfect month.'),
    family: GoalFamily.identity,
    curve: GoalCurve.linear,
    valueMode: ValueMode.tree,
    unit: _l('%', '%'),
    identityDays: 120,
    iconKey: 'people',
    seeds: [
      TaskSeed(
        localKey: 'out',
        name: _l('Sono uscito', 'I went out'),
        iconKey: 'people',
        kind: TaskKind.complete,
        boost: TaskBoost.occasionSignal,
        anchorKey: 'goal_social_out',
        days: _all,
        start: 0,
        end: 23,
        role: _l('Il segnale d’occasione: conta solo quando lo segni.',
            'The occasion signal: counts only when you mark it.'),
      ),
      TaskSeed(
        localKey: 'drink',
        name: _l('Non esagerare con l’alcol', 'Don’t overdo alcohol'),
        iconKey: 'noalcohol',
        kind: TaskKind.maintenance,
        boost: TaskBoost.occasion,
        triggerAnchorKey: 'goal_social_out',
        windowMinutes: 0,
        days: _all,
        role: _l('Mantenimento a occasione: solo nei giorni in cui esci.',
            'Occasion maintenance: only on days you go out.'),
        criteria: [_l('Al massimo due drink', 'Two drinks at most')],
        upgrades: [
          _up('Aggiungi: non ridere alle tue battute.',
              'Add: don’t laugh at your own jokes.',
              unlocks: ['jokes']),
        ],
      ),
      TaskSeed(
        localKey: 'jokes',
        root: false,
        name: _l('Non ridere alle tue battute', 'Don’t laugh at your own jokes'),
        iconKey: 'mood',
        kind: TaskKind.maintenance,
        boost: TaskBoost.occasion,
        triggerAnchorKey: 'goal_social_out',
        windowMinutes: 0,
        days: _all,
        role: _l('Ramo a occasione.', 'Occasion branch.'),
      ),
      TaskSeed(
        localKey: 'reach',
        name: _l('Scrivi a qualcuno che non senti da un mese',
            'Text someone you haven’t heard from in a month'),
        iconKey: 'message',
        kind: TaskKind.complete,
        period: DomainPeriod.weekly,
        days: _all,
        start: 0,
        end: 23,
        role: _l('Check asincrono, fuori dall’interazione.',
            'Asynchronous check, outside the interaction.'),
      ),
    ],
  ),
  // ------------------------------------------------------------ ASTINENZA
  GoalTemplate(
    id: 'quit',
    category: _l('Smettere', 'Quit'),
    name: _l('Smettere di…', 'Quit…'),
    description: _l(
        'L’astinenza diventa un obiettivo: la task (registrata come '
            'mantenimento, campana e ruggine incluse) si chiude con lui a ~3τ.',
        'Abstinence becomes a goal: its task (logged as maintenance, bell curve '
            'and rust included) closes with it at ~3τ.'),
    family: GoalFamily.abstinence,
    curve: GoalCurve.linear,
    valueMode: ValueMode.streak,
    unit: _l('giorni', 'days'),
    askName: true,
    iconKey: 'avoid',
    valueSeedKey: 'abst',
    seeds: [
      TaskSeed(
        localKey: 'abst',
        name: _l('Astinenza', 'Abstinence'),
        iconKey: 'avoid',
        kind: TaskKind.abstinence,
        days: _all,
        start: 0,
        end: 23,
        role: _l('Pulito = intatta, segnala solo la ricaduta.',
            'Clean = intact, flag only a relapse.'),
      ),
    ],
  ),
];

GoalTemplate? goalTemplateById(String id) {
  for (final t in goalTemplates) {
    if (t.id == id) return t;
  }
  return null;
}

/// Albero di un modello dal suo pack id ('goal:<id>').
HabitPack? goalTreeById(String packId) {
  if (!isGoalPackId(packId)) return null;
  return goalTemplateById(packId.substring(5))?.tree;
}
