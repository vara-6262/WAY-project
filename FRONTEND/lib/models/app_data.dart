import '../data/dates.dart';
import 'models.dart';

enum TrendRange { week, month, year }

extension TrendRangeLabel on TrendRange {
  String get label => switch (this) {
        TrendRange.week => '7 giorni',
        TrendRange.month => '30 giorni',
        TrendRange.year => '12 mesi',
      };
}

/// Le due modalita' del prototipo: la demo gia' popolata e la
/// configurazione da zero, ciascuna con il proprio archivio.
enum PrototypeMode { proxy, zero }

/// Tappe del primo utilizzo. Sono uno stato salvato, non un contatore in
/// memoria: se l'utente chiude l'app a meta' tutorial, riprende da li'.
enum OnboardingStage {
  welcome, // nuovo onboarding a schermo intero (promessa -> pack -> promemoria)
  taskIntro,
  taskWizard,
  coreIntro,
  placesInvite,
  placeIntro,
  placeWizard,
  done,
}

class OnboardingState {
  const OnboardingState({
    required this.stage,
    required this.criteriaSeen,
    required this.completeSeen,
    required this.measureSeen,
  });

  final OnboardingStage stage;

  /// Concetti gia' spiegati: non si ripetono alla seconda task.
  final bool criteriaSeen;
  final bool completeSeen;
  final bool measureSeen;

  static const start = OnboardingState(
    stage: OnboardingStage.welcome,
    criteriaSeen: false,
    completeSeen: false,
    measureSeen: false,
  );

  static const finished = OnboardingState(
    stage: OnboardingStage.done,
    criteriaSeen: true,
    completeSeen: true,
    measureSeen: true,
  );

  bool get active => stage != OnboardingStage.done;

  OnboardingState copyWith({
    OnboardingStage? stage,
    bool? criteriaSeen,
    bool? completeSeen,
    bool? measureSeen,
  }) {
    return OnboardingState(
      stage: stage ?? this.stage,
      criteriaSeen: criteriaSeen ?? this.criteriaSeen,
      completeSeen: completeSeen ?? this.completeSeen,
      measureSeen: measureSeen ?? this.measureSeen,
    );
  }

  Map<String, dynamic> toJson() => {
        'stage': stage.name,
        'criteriaSeen': criteriaSeen,
        'completeSeen': completeSeen,
        'measureSeen': measureSeen,
      };

  factory OnboardingState.fromJson(Map<String, dynamic> j) => OnboardingState(
        stage: OnboardingStage.values.firstWhere(
          (s) => s.name == j['stage'],
          orElse: () => OnboardingStage.done,
        ),
        criteriaSeen: j['criteriaSeen'] as bool? ?? false,
        completeSeen: j['completeSeen'] as bool? ?? false,
        measureSeen: j['measureSeen'] as bool? ?? false,
      );
}

/// Stato completo dell'app. Immutabile: ogni modifica passa da copyWith,
/// cosi' Riverpod sa sempre quando ridisegnare.
class AppData {
  const AppData({
    required this.tasks,
    required this.coreIds,
    required this.places,
    required this.activePlaceId,
    required this.log,
    required this.dismissedLevelUps,
    required this.range,
    required this.onboarding,
    this.ledger = const {},
    this.ledgerPct = const {},
    this.reviewed = const {},
    this.lastLifecycleDay = '',
    this.hiddenDay = '',
    this.hidden = const [],
    this.presentDays = const {},
    this.doneAt = const {},
    this.pausedPackIds = const {},
    this.anchorPrimary = const {},
  });

  final List<Task> tasks;

  /// Le task della Core Session, attive in ogni ambiente che la tiene accesa.
  final List<String> coreIds;
  final List<Place> places;

  /// Un solo ambiente per volta puo' stare nell'hub.
  final String? activePlaceId;

  /// dataKey -> (taskId -> quantita' registrata quel giorno).
  final Map<String, Map<String, double>> log;
  final List<String> dismissedLevelUps;
  final TrendRange range;
  final OnboardingState onboarding;

  /// dataKey -> punti sigillati del giorno (consolidati / rivisti).
  final Map<String, double> ledger;

  /// dataKey -> percentuale Sabus SIGILLATA del giorno (congelata, non si
  /// ricalcola piu' col passare degli upgrade/bonus).
  final Map<String, int> ledgerPct;

  /// dataKey dei giorni gia' rivisti (una review per giorno).
  final Set<String> reviewed;

  /// Ultimo giorno processato per i contatori del ciclo di vita.
  final String lastLifecycleDay;

  /// Task nascoste manualmente (swipe) e il giorno a cui si riferiscono.
  final String hiddenDay;
  final List<String> hidden;

  /// dataKey dei giorni in cui l'utente era PRESENTE (ha interagito).
  /// I giorni assenti sono neutri: lo scoring li congela (freeze), cosi'
  /// l'app non genera dati non reali mentre l'utente non la usa.
  final Set<String> presentDays;

  /// dataKey -> (taskId -> minuto del giorno in cui la task e' stata completata).
  /// Serve alla codipendenza: da quando si e' aperta la finestra del trigger.
  /// Registrato solo per complete/measure (le uniche che fanno da trigger).
  final Map<String, Map<String, int>> doneAt;

  /// Pack applicati ma SOSPESI (toggle off): le loro task restano salvate ma
  /// escono dallo scope (lo streak si congela, come la dormienza).
  final Set<String> pausedPackIds;

  /// anchorKey -> id della task scelta come PRIMARIA per quell'ancora. Le altre
  /// task live con lo stesso anchorKey vengono soppresse (fuori scope). Se la
  /// primaria non e' piu' live, si ricade sulla prima disponibile.
  final Map<String, String> anchorPrimary;

  AppData copyWith({
    List<Task>? tasks,
    List<String>? coreIds,
    List<Place>? places,
    String? activePlaceId,
    bool clearActivePlace = false,
    Map<String, Map<String, double>>? log,
    List<String>? dismissedLevelUps,
    TrendRange? range,
    OnboardingState? onboarding,
    Map<String, double>? ledger,
    Map<String, int>? ledgerPct,
    Set<String>? reviewed,
    String? lastLifecycleDay,
    String? hiddenDay,
    List<String>? hidden,
    Set<String>? presentDays,
    Map<String, Map<String, int>>? doneAt,
    Set<String>? pausedPackIds,
    Map<String, String>? anchorPrimary,
  }) {
    return AppData(
      tasks: tasks ?? this.tasks,
      coreIds: coreIds ?? this.coreIds,
      places: places ?? this.places,
      activePlaceId:
          clearActivePlace ? null : (activePlaceId ?? this.activePlaceId),
      log: log ?? this.log,
      dismissedLevelUps: dismissedLevelUps ?? this.dismissedLevelUps,
      range: range ?? this.range,
      onboarding: onboarding ?? this.onboarding,
      ledger: ledger ?? this.ledger,
      ledgerPct: ledgerPct ?? this.ledgerPct,
      reviewed: reviewed ?? this.reviewed,
      lastLifecycleDay: lastLifecycleDay ?? this.lastLifecycleDay,
      hiddenDay: hiddenDay ?? this.hiddenDay,
      hidden: hidden ?? this.hidden,
      presentDays: presentDays ?? this.presentDays,
      doneAt: doneAt ?? this.doneAt,
      pausedPackIds: pausedPackIds ?? this.pausedPackIds,
      anchorPrimary: anchorPrimary ?? this.anchorPrimary,
    );
  }

  Map<String, dynamic> toJson() => {
        'tasks': tasks.map((t) => t.toJson()).toList(),
        'coreIds': coreIds,
        'places': places.map((p) => p.toJson()).toList(),
        'activePlaceId': activePlaceId,
        'log': log.map(
          (day, values) => MapEntry(day, values.map((k, v) => MapEntry(k, v))),
        ),
        'dismissedLevelUps': dismissedLevelUps,
        'range': range.name,
        'onboarding': onboarding.toJson(),
        'ledger': ledger,
        'ledgerPct': ledgerPct,
        'reviewed': reviewed.toList(),
        'lastLifecycleDay': lastLifecycleDay,
        'hiddenDay': hiddenDay,
        'hidden': hidden,
        'presentDays': presentDays.toList(),
        'doneAt': doneAt.map(
          (day, m) => MapEntry(day, m.map((k, v) => MapEntry(k, v))),
        ),
        'pausedPackIds': pausedPackIds.toList(),
        'anchorPrimary': anchorPrimary,
      };

  factory AppData.fromJson(Map<String, dynamic> j) {
    final rawLog = (j['log'] as Map<String, dynamic>? ?? const {});
    return AppData(
      tasks: (j['tasks'] as List<dynamic>? ?? const [])
          .map((e) => Task.fromJson(e as Map<String, dynamic>))
          .toList(),
      coreIds: (j['coreIds'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      places: (j['places'] as List<dynamic>? ?? const [])
          .map((e) => Place.fromJson(e as Map<String, dynamic>))
          .toList(),
      activePlaceId: j['activePlaceId'] as String?,
      log: rawLog.map(
        (day, values) => MapEntry(
          day,
          (values as Map<String, dynamic>)
              .map((k, v) => MapEntry(k, (v as num).toDouble())),
        ),
      ),
      dismissedLevelUps: (j['dismissedLevelUps'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      range: TrendRange.values.firstWhere(
        (r) => r.name == j['range'],
        orElse: () => TrendRange.week,
      ),
      onboarding: j['onboarding'] == null
          ? OnboardingState.finished
          : OnboardingState.fromJson(j['onboarding'] as Map<String, dynamic>),
      ledger: (j['ledger'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, (v as num).toDouble())),
      ledgerPct: (j['ledgerPct'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, (v as num).toInt())),
      reviewed: ((j['reviewed'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toSet()),
      lastLifecycleDay: j['lastLifecycleDay'] as String? ?? '',
      hiddenDay: j['hiddenDay'] as String? ?? '',
      hidden: ((j['hidden'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList()),
      presentDays: ((j['presentDays'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toSet()),
      doneAt: (j['doneAt'] as Map<String, dynamic>? ?? const {}).map(
        (day, m) => MapEntry(
          day,
          (m as Map<String, dynamic>)
              .map((k, v) => MapEntry(k, (v as num).toInt())),
        ),
      ),
      pausedPackIds: ((j['pausedPackIds'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toSet()),
      anchorPrimary: (j['anchorPrimary'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, v as String)),
    );
  }
}

/// Tutte le letture derivate stanno qui: nessuna schermata ricalcola a
/// modo suo, e la regola del prodotto vive in un posto solo.
extension AppStats on AppData {
  /// C'e' la giornata di ieri da rivedere (non ancora rivista)?
  bool get reviewAvailable {
    final y = Dates.addDays(Dates.today(), -1);
    if (reviewed.contains(Dates.key(y))) return false;
    return tasksFor(y).isNotEmpty;
  }

  Task? taskById(String id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  Place? get activePlace {
    if (activePlaceId == null) return null;
    for (final p in places) {
      if (p.id == activePlaceId) return p;
    }
    return null;
  }

  bool isCore(String taskId) => coreIds.contains(taskId);

  /// Le task in carico nell'ambiente attivo, nucleo incluso quando previsto.
  /// Senza ambiente attivo resta solo la Core Session.
  List<Task> tasksInScope() {
    final place = activePlace;
    final ids = <String>[];
    if (place == null) {
      ids.addAll(coreIds);
    } else {
      if (place.useCore) ids.addAll(coreIds);
      for (final id in place.taskIds) {
        if (!ids.contains(id)) ids.add(id);
      }
    }
    final scoped = ids.map(taskById).whereType<Task>().toList();
    // Le task dei pack applicati (non sospesi) stanno SEMPRE in scope, sopra
    // l'ambiente attivo: un pack e' una routine che porti con te ovunque.
    for (final t in tasks) {
      if (t.packId != null &&
          !pausedPackIds.contains(t.packId) &&
          !isAnchorSuppressed(t)) {
        if (!scoped.any((x) => x.id == t.id)) scoped.add(t);
      }
    }
    return List<Task>.unmodifiable(scoped);
  }

  /// Id dei pack attualmente applicati (hanno almeno una task installata).
  Set<String> get appliedPackIds =>
      {for (final t in tasks) if (t.packId != null) t.packId!};

  /// Le task installate da un dato pack.
  List<Task> tasksOfPack(String packId) =>
      tasks.where((t) => t.packId == packId).toList(growable: false);

  // --- Ancore condivise -----------------------------------------------------

  /// Le task "live" (non sospese) che portano un dato anchorKey.
  List<Task> _liveAnchorTasks(String key) => tasks
      .where((t) =>
          t.anchorKey == key &&
          (t.packId == null || !pausedPackIds.contains(t.packId)))
      .toList();

  /// La task PRIMARIA attiva per un anchorKey (scelta utente, o la prima
  /// disponibile se la scelta non e' piu' live).
  String? effectiveAnchorTaskId(String key) {
    final live = _liveAnchorTasks(key);
    if (live.isEmpty) return null;
    final chosen = anchorPrimary[key];
    if (chosen != null && live.any((t) => t.id == chosen)) return chosen;
    return live.first.id;
  }

  /// Questa task e' una duplicata di ancora attualmente SOPPRESSA?
  bool isAnchorSuppressed(Task t) {
    final key = t.anchorKey;
    if (key == null) return false;
    final live = _liveAnchorTasks(key);
    if (live.length <= 1) return false;
    return effectiveAnchorTaskId(key) != t.id;
  }

  /// Risolve il trigger effettivo di una codipendente: per ancora (dinamico) o
  /// fisso (triggerId). Null se non risolvibile.
  String? resolveTriggerId(Task t) {
    final key = t.triggerAnchorKey;
    if (key != null) return effectiveAnchorTaskId(key);
    return t.triggerId;
  }

  /// Conflitti d'ancora introdotti da un pack appena applicato: anchorKey ->
  /// candidati (per il dialog di scelta della primaria).
  Map<String, List<Task>> anchorConflicts(String packId) {
    final out = <String, List<Task>>{};
    for (final t
        in tasks.where((x) => x.packId == packId && x.anchorKey != null)) {
      final live = _liveAnchorTasks(t.anchorKey!);
      if (live.length > 1) out[t.anchorKey!] = live;
    }
    return out;
  }

  List<Task> tasksFor(DateTime day) => tasksInScope()
      .where((t) => !t.archived && t.activeOn(day))
      .toList(growable: false);

  double valueOf(Task task, DateTime day) => log[Dates.key(day)]?[task.id] ?? 0;

  /// Primo giorno con dati reali: il più vecchio tra le voci di log e le date
  /// di creazione delle task. Base per la vista "Storico". Oggi se vuoto.
  DateTime get firstLoggedDay {
    DateTime? min;
    for (final k in log.keys) {
      final d = Dates.parse(k);
      if (min == null || d.isBefore(min)) min = d;
    }
    for (final t in tasks) {
      final c = t.createdOn;
      if (c != null) {
        final cd = Dates.dayOf(c);
        if (min == null || cd.isBefore(min)) min = cd;
      }
    }
    return min ?? Dates.today();
  }

  /// Minuto del giorno in cui [taskId] e' stata completata in [day], se c'e'.
  int? doneMinute(String taskId, DateTime day) => doneAt[Dates.key(day)]?[taskId];

  /// Percentuale della singola task in un giorno. Puo' superare 100.
  int percentOf(Task task, DateTime day) {
    final v = valueOf(task, day);
    if (task.kind == TaskKind.maintenance) return v == 0 ? 100 : 0;
    if (task.kind == TaskKind.abstinence) return v == 0 ? 100 : 0;
    if (task.kind == TaskKind.complete) return v > 0 ? 100 : 0;
    if (task.target <= 0) return 0;
    return (v / task.target * 100).round();
  }

  /// Percentuale della giornata: media delle task attive quel giorno.
  /// Null quando la giornata non prevede nessuna task: e' una giornata
  /// libera, non una giornata a zero.
  int? dayScore(DateTime day) {
    final list = tasksFor(day);
    if (list.isEmpty) return null;
    var sum = 0;
    for (final t in list) {
      sum += percentOf(t, day);
    }
    return (sum / list.length).round();
  }

  /// Giorni consecutivi chiusi al 100%. I giorni senza task previste non
  /// spezzano la serie: non erano giornate da vincere.
  int dayStreak() {
    final today = Dates.today();
    var n = 0;
    for (var i = 0; i < 400; i++) {
      final s = dayScore(Dates.addDays(today, -i));
      if (s == null) continue;
      if (s >= 100) {
        n++;
      } else {
        break;
      }
    }
    return n;
  }

  /// Prima task costante abbastanza da meritare una proposta di livello.
  Task? levelUpCandidate() {
    for (final t in tasks) {
      if (t.streak >= 20 && t.level < 5 && !dismissedLevelUps.contains(t.id)) {
        return t;
      }
    }
    return null;
  }

  List<Task> tasksOf(Place place) {
    final ids = <String>[];
    if (place.useCore) ids.addAll(coreIds);
    for (final id in place.taskIds) {
      if (!ids.contains(id)) ids.add(id);
    }
    return ids.map(taskById).whereType<Task>().toList(growable: false);
  }

  int loadOf(Place place) => tasksOf(place).length;

  /// Solo le task PROPRIE dell'ambiente (escluso il core, che e' globale).
  /// Usato nell'anteprima delle card: il core non va contato come "dell'ambiente".
  int ownLoadOf(Place place) {
    final core = coreIds.toSet();
    return place.taskIds.where((id) => !core.contains(id)).length;
  }
}
