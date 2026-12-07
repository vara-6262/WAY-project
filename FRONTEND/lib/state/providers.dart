import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/dates.dart';
import '../l10n/strings.dart';
import '../data/seed.dart';
import '../data/packs.dart';
import '../models/app_data.dart';
import '../models/sabus_scoring.dart';
import '../theme/way_colors.dart';
import '../services/notifications.dart';
import '../models/models.dart';

const proxyKey = 'way.prototype.v1';
const zeroKey = 'way.prototype.zero.v1';
const modeKey = 'way.prototype.mode.v1';

/// Contesto d'uso dell'editor unico (il task wizard): la stessa interfaccia
/// serve creazione, modifica, upgrade e riconfigurazione; cambia solo cosa
/// succede allo stato di progressione al salvataggio.
enum TaskEditMode { create, edit, upgrade, reconfig }

String storageKeyFor(PrototypeMode mode) =>
    mode == PrototypeMode.zero ? zeroKey : proxyKey;

/// Quello che main() legge dal disco prima del primo frame.
class Bootstrap {
  const Bootstrap({required this.mode, required this.data});

  final PrototypeMode mode;
  final AppData data;

  static Bootstrap load(SharedPreferences prefs) {
    // Default 'zero' (app vuota + tutorial) per le NUOVE installazioni.
    // 'proxy' (dati demo) solo se esplicitamente salvato: e' un residuo del
    // prototipo, un utente reale parte da zero e viene guidato dall'onboarding.
    final mode = prefs.getString(modeKey) == 'proxy'
        ? PrototypeMode.proxy
        : PrototypeMode.zero;
    return Bootstrap(mode: mode, data: readData(prefs, mode));
  }

  static AppData readData(SharedPreferences prefs, PrototypeMode mode) {
    final raw = prefs.getString(storageKeyFor(mode));
    if (raw == null) return freshData(mode);
    try {
      return AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Archivio illeggibile (formato vecchio, dato corrotto): si riparte
      // pulito invece di aprire l'app su una schermata rotta.
      return freshData(mode);
    }
  }

  static AppData freshData(PrototypeMode mode) =>
      mode == PrototypeMode.zero ? buildEmptyData() : buildProxyData();
}

/// Riempiti da main() con override.
final prefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('prefsProvider va sovrascritto in main()'),
);
final bootstrapProvider = Provider<Bootstrap>(
  (ref) => throw UnimplementedError('bootstrapProvider va sovrascritto in main()'),
);

final modeProvider =
    NotifierProvider<ModeController, PrototypeMode>(ModeController.new);

final appProvider = NotifierProvider<AppController, AppData>(AppController.new);

/// Selettori: i widget guardano solo la fetta che li riguarda.
final activePlaceProvider = Provider<Place?>(
  (ref) => ref.watch(appProvider).activePlace,
);
final onboardingProvider = Provider<OnboardingState>(
  (ref) => ref.watch(appProvider).onboarding,
);

/// Il tutorial esiste solo nella modalita' "configura da 0".
final tutorialActiveProvider = Provider<bool>((ref) {
  final mode = ref.watch(modeProvider);
  final ob = ref.watch(onboardingProvider);
  return mode == PrototypeMode.zero && ob.active;
});

String newId() {
  final r = Random();
  return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${r.nextInt(46656).toRadixString(36)}';
}

class ModeController extends Notifier<PrototypeMode> {
  @override
  PrototypeMode build() => ref.read(bootstrapProvider).mode;

  void set(PrototypeMode next) {
    if (next == state) return;
    final prefs = ref.read(prefsProvider);
    prefs.setString(modeKey, next.name);
    state = next;
    // Ogni modalita' ha il suo archivio: passare da una all'altra non
    // distrugge il lavoro fatto nell'altra.
    ref.read(appProvider.notifier).loadFor(next);
  }
}

class AppController extends Notifier<AppData> {
  @override
  AppData build() =>
      _reconcileDormancy(_consolidate(ref.read(bootstrapProvider).data));

  PrototypeMode get _mode => ref.read(modeProvider);

  Timer? _backupTimer;

  void _write(AppData next) {
    final reconciled = _reconcileDormancy(next);
    state = reconciled;
    final prefs = ref.read(prefsProvider);
    // Salvataggio non atteso: la UI non deve mai fermarsi per una scrittura.
    prefs.setString(storageKeyFor(_mode), jsonEncode(reconciled.toJson()));
    _scheduleAutoBackup();
  }

  /// Aggiorna dormantSince di ogni task in base allo scope: una task non in
  /// core ne' in alcun ambiente diventa dormiente (streak congelato); se rientra
  /// in scope torna attiva. Centralizzato qui -> copre OGNI cambio di scope.
  AppData _reconcileDormancy(AppData d) {
    final today = Dates.today();
    final active = <String>{...d.coreIds};
    for (final p in d.places) {
      active.addAll(p.taskIds);
    }
    var changed = false;
    final tasks = <Task>[];
    for (final t in d.tasks) {
      final inScope = active.contains(t.id) ||
          (t.packId != null && !d.pausedPackIds.contains(t.packId));
      if (inScope && t.dormantSince != null) {
        tasks.add(t.copyWith(clearDormant: true));
        changed = true;
      } else if (!inScope && t.dormantSince == null) {
        tasks.add(t.copyWith(dormantSince: today));
        changed = true;
      } else {
        tasks.add(t);
      }
    }
    return changed ? d.copyWith(tasks: tasks) : d;
  }

  /// Auto-backup su file esterno retrievable, debounced (coalescia i tap).
  /// NB: sopravvive a crash/corruzione/reinstall, NON alla disinstallazione
  /// (per quella serve "Condividi backup" verso Drive/File).
  void _scheduleAutoBackup() {
    _backupTimer?.cancel();
    final json = exportState();
    final mode = _mode.name;
    _backupTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_writeExternalBackup('way_backup_$mode.json', json));
    });
  }

  Future<void> _writeExternalBackup(String name, String content) async {
    try {
      final dir = await getExternalStorageDirectory();
      if (dir == null) return;
      await File('${dir.path}/$name').writeAsString(content, flush: true);
    } catch (_) {
      // storage non disponibile: l'app non deve mai rompersi per il backup.
    }
  }

  void loadFor(PrototypeMode mode) {
    state = Bootstrap.readData(ref.read(prefsProvider), mode);
  }

  void resetCurrentMode() => _write(Bootstrap.freshData(_mode));

  /// Esporta lo stato corrente come JSON (backup manuale).
  String exportState() =>
      jsonEncode({'schema': 2, 'mode': _mode.name, 'data': state.toJson()});

  /// Importa uno stato da JSON. Ritorna false se il backup non e' valido.
  bool importState(String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final data = _migrateImported(
          AppData.fromJson(j['data'] as Map<String, dynamic>));
      _write(data);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ripara i backup vecchi: le task di un pack salvate prima che la
  /// codipendenza per ancora venisse serializzata tornano come timeframe fisso.
  /// Le ricostruiamo dal blueprint (packId + packSeedKey), unica fonte
  /// affidabile del loro tipo. Aggiunge soltanto, non rimuove mai.
  AppData _migrateImported(AppData d) {
    var changed = false;
    final tasks = d.tasks.map((t) {
      if (t.packId == null || t.packSeedKey == null) return t;
      final seed = packSeed(t.packId!, t.packSeedKey);
      if (seed == null) return t;
      final needsAnchor =
          seed.triggerAnchorKey != null && t.triggerAnchorKey == null;
      final needsKey = seed.anchorKey != null && t.anchorKey == null;
      if (!needsAnchor && !needsKey) return t;
      changed = true;
      return t.copyWith(
        triggerAnchorKey: needsAnchor ? seed.triggerAnchorKey : null,
        anchorKey: needsKey ? seed.anchorKey : null,
        // Una codipendente non ha orario fisso: lo normalizziamo.
        start: seed.triggerAnchorKey != null ? 0 : null,
        end: seed.triggerAnchorKey != null ? 23 : null,
      );
    }).toList();
    return changed ? d.copyWith(tasks: tasks) : d;
  }

  // ---- Rollover / snapshot ----
  Map<String, Map<String, double>> _deepLog(AppData d) => {
        for (final e in d.log.entries) e.key: Map<String, double>.from(e.value),
      };

  double _basePoints(AppData d, String dateKey) =>
      d.dayPoints(Dates.parse(dateKey));

  /// Consolida i giorni passati non ancora sigillati (ledger dai valori del log).
  AppData _consolidate(AppData d) {
    final todayKey = Dates.key(Dates.today());
    final ledger = Map<String, double>.from(d.ledger);
    final ledgerPct = Map<String, int>.from(d.ledgerPct);
    for (final k in d.log.keys) {
      if (k.compareTo(todayKey) >= 0) continue;
      // Sigillo una volta sola: un giorno passato non si ricalcola piu'
      // (ne' base ne' percentuale) -> niente drift retroattivo da upgrade/bonus.
      if (ledger.containsKey(k) && ledgerPct.containsKey(k)) continue;
      final day = Dates.parse(k);
      final b = ledger[k] ?? _basePoints(d, k);
      ledger[k] = b;
      final exp = d.expectedPointsFor(day);
      ledgerPct[k] = exp > 0
          ? (b * (1 + d.dayBonusFraction(day)) / exp * 100).round()
          : 0;
    }
    // Ciclo di vita: conta successi/fallimenti sui giorni chiusi (< ieri).
    final succ = {for (final t in d.tasks) t.id: t.succ};
    final fail = {for (final t in d.tasks) t.id: t.fail};
    final rust = {for (final t in d.tasks) t.id: t.rust};
    var last = d.lastLifecycleDay;
    final yesterday = Dates.addDays(Dates.today(), -1);
    // Punto di partenza: giorno dopo l'ultimo processato; alla prima volta il
    // piu' vecchio giorno del log (o ieri se non c'e' storia).
    DateTime cursor;
    if (last.isEmpty) {
      final keys = d.log.keys.toList()..sort();
      cursor = keys.isEmpty ? yesterday : Dates.parse(keys.first);
    } else {
      cursor = Dates.addDays(Dates.parse(last), 1);
    }
    // Itera OGNI giorno di calendario fino a ieri (escluso): cosi' anche i
    // giorni completamente saltati (senza voce nel log) contano come fallimenti.
    for (var i = 0; i < 500 && cursor.isBefore(yesterday); i++) {
      final day = cursor;
      final k = Dates.key(day);
      // Giorno assente = freeze: niente succ/fail (ne' inflazione mantenimenti
      // ne' fallimenti da assenza). Si salta, resta neutro.
      if (!d.wasPresent(day)) {
        last = k;
        cursor = Dates.addDays(cursor, 1);
        continue;
      }
      for (final t in d.tasks) {
        if (t.archived) continue;
        if (!d.existsOn(t, day)) continue; // non esisteva ancora
        bool? counted; // null = oggi non e' un'occorrenza valutata
        if (t.kind == TaskKind.abstinence) {
          // L'astinenza non usa succ/fail (ha la sua curva), ma arrugginisce se
          // si ricade: pulito = ok, ricaduta = mancata.
          counted = d.taskCounts(t, day);
        } else if (t.period == DomainPeriod.weekly) {
          // Settimanale: valutata una volta, alla chiusura settimana (domenica).
          if (day.weekday == DateTime.sunday) {
            final monday = Dates.mondayOf(day);
            if (d.weekHasScheduled(t, monday)) {
              counted = d.weekCounted(t, monday);
              if (counted) {
                succ[t.id] = (succ[t.id] ?? 0) + 1;
                fail[t.id] = 0;
              } else {
                fail[t.id] = (fail[t.id] ?? 0) + 1;
                succ[t.id] = 0;
              }
            }
          }
        } else {
          if (d.appliesOn(t, day)) {
            counted = d.taskCounts(t, day);
            if (counted) {
              succ[t.id] = (succ[t.id] ?? 0) + 1;
              fail[t.id] = 0;
            } else {
              fail[t.id] = (fail[t.id] ?? 0) + 1;
              succ[t.id] = 0;
            }
          }
        }
      }
      last = k;
      cursor = Dates.addDays(cursor, 1);
    }
    // Ruggine: ricalcolata foldando lo storico (niente cold-start, niente
    // drift). Indipendente da lastLifecycleDay, quindi backfilla subito anche i
    // backup vecchi. La riparazione richiede consistenza (vedi foldRust).
    for (final t in d.tasks) {
      if (t.archived) continue;
      rust[t.id] = d.foldRust(t);
    }
    final tasks = d.tasks.map((t) {
      if (t.archived) return t;
      final nr = rust[t.id] ?? t.rust;
      if (t.kind == TaskKind.abstinence) return t.copyWith(rust: nr);
      return t.copyWith(succ: succ[t.id], fail: fail[t.id], rust: nr);
    }).toList();
    return d.copyWith(
        ledger: ledger,
        ledgerPct: ledgerPct,
        tasks: tasks,
        lastLifecycleDay: last);
  }

  // ---- Ciclo di vita: azioni ----
  List<Criterion> _mkCriteria(List<String> texts) => [
        for (var i = 0; i < texts.length; i++)
          Criterion(
              id: 'c${DateTime.now().microsecondsSinceEpoch}_$i',
              text: texts[i]),
      ];

  void applyUpgrade(
    Task t, {
    String? name,
    String? iconKey,
    required List<String> requirements,
    required List<int> days,
    required int start,
    required int end,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    bool toNumber = false,
    String? triggerId,
    int? windowMinutes,
  }) {
    final nextLevel = t.level + 1;
    final newKind = kind ??
        (toNumber && t.kind == TaskKind.complete ? TaskKind.measure : t.kind);
    final anchor = t.triggerAnchorKey != null;
    final isAbst = newKind == TaskKind.abstinence;
    final codep = (anchor || triggerId != null) && !isAbst;
    var up = t.copyWith(
      name: name ?? t.name,
      iconKey: iconKey ?? t.iconKey,
      level: nextLevel,
      peakLevel: nextLevel > t.peakLevel ? nextLevel : t.peakLevel,
      succ: 0,
      fail: 0,
      streakSince: Dates.today(),
      editableUntil: DateTime.now().add(const Duration(hours: 12)),
      // Impila lo stato PRE-upgrade: il level down lo ripristina.
      levelHistory: [...t.levelHistory, _levelSnapshot(t)],
      criteria: _mkCriteria(requirements),
      kind: newKind,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: isAbst ? const [0, 1, 2, 3, 4, 5, 6] : days,
      start: (codep || isAbst) ? 0 : start,
      end: (codep || isAbst) ? 23 : end,
      period: (codep || isAbst) ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
    );
    if (newKind == TaskKind.measure) {
      up = up.copyWith(
          target: target ?? (t.kind == TaskKind.measure ? t.target : 1));
    }
    if (codep) {
      final trig = state.taskById(triggerId ?? state.resolveTriggerId(t) ?? '');
      final allowed = trig?.days ?? up.days;
      final clamped = up.days.where(allowed.contains).toList();
      up = up.copyWith(days: clamped.isEmpty ? allowed : clamped);
    }
    updateTask(up);
  }

  /// "Mantieni": azzera i contatori e lo streak (ferma la crescita del bonus)
  /// senza toccare livello o configurazione.
  /// Consolida: blocca gli upgrade per sempre; lo streak prosegue a oltranza
  /// (non azzera nulla). Resta comunque declassabile in caso di fallimenti.
  void consolidateTask(Task t) => updateTask(t.copyWith(locked: true));

  /// Modifica nella finestra di 12h. L'editor unico (wizard) puo' riscrivere
  /// quasi tutto: nome, icona, tipo, requisiti, target, curva, finestra. La
  /// codipendenza segue il triggerId passato dall'editor (null = timeframe
  /// fisso); l'ancora dei pack non si tocca mai (resta codipendente).
  void applyTaskEdit(
    Task t, {
    required String name,
    String? iconKey,
    required List<String> requirements,
    required List<int> days,
    required int start,
    required int end,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    String? triggerId,
    int? windowMinutes,
  }) {
    final anchor = t.triggerAnchorKey != null;
    final codep = anchor || triggerId != null;
    updateTask(t.copyWith(
      name: name,
      iconKey: iconKey ?? t.iconKey,
      criteria: _mkCriteria(requirements),

      kind: kind ?? t.kind,
      target: target ?? t.target,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: days,
      start: codep ? 0 : start,
      end: codep ? 23 : end,
      period: codep ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
    ));
  }

  // --- Storico livelli (per il level down) ----------------------------------

  /// Fotografa la configurazione che definisce il livello attuale.
  Map<String, dynamic> _levelSnapshot(Task t) => {
        'criteria': t.criteria.map((c) => c.toJson()).toList(),
        'kind': t.kind.name,
        'target': t.target,
        'days': t.days,
        'start': t.start,
        'end': t.end,
        'period': t.period.name,
        'windowMinutes': t.windowMinutes,
      };

  Task _restoreSnapshot(Task t, Map<String, dynamic> s) => t.copyWith(
        criteria: (s['criteria'] as List)
            .map((j) => Criterion.fromJson(Map<String, dynamic>.from(j as Map)))
            .toList(),
        kind: TaskKind.values.byName(s['kind'] as String),
        target: (s['target'] as num).toDouble(),
        days: (s['days'] as List).map((e) => e as int).toList(),
        start: s['start'] as int,
        end: s['end'] as int,
        period: DomainPeriod.values.byName(s['period'] as String),
        windowMinutes: (s['windowMinutes'] as num).toInt(),
      );

  /// Scende di un livello RIPRISTINANDO lo stato precedente dallo storico
  /// (criteri, tipo, target, giorni, orario, periodo, finestra). Se non c'e'
  /// storico (task vecchie), scala solo il livello.
  void levelDown(Task t) {
    if (t.level <= 0) return;
    final hist = [...t.levelHistory];
    if (hist.isEmpty) {
      updateTask(t.copyWith(
        level: t.level - 1,
        succ: 0,
        fail: 0,
        streakSince: Dates.today(),
        rust: 0,
        rustSince: Dates.today(), // foglio pulito: il fold riparte da oggi
      ));
      return;
    }
    final snap = hist.removeLast();
    final r = _restoreSnapshot(t, snap).copyWith(
      level: t.level - 1,
      succ: 0,
      fail: 0,
      streakSince: Dates.today(),
      editableUntil: DateTime.now().add(const Duration(hours: 12)),
      levelHistory: hist,
      rust: 0,
      rustSince: Dates.today(), // foglio pulito: il fold riparte da oggi
    );
    updateTask(r);
  }

  void applyReconfig(
    Task t, {
    String? name,
    String? iconKey,
    required List<String> requirements,
    required List<int> days,
    required int start,
    required int end,
    required DomainPeriod period,
    TaskKind? kind,
    double? target,
    RewardCurve? reward,
    int? tau,
    bool downgrade = false,
    String? triggerId,
    int? windowMinutes,
  }) {
    final newKind = kind ?? t.kind;
    final anchor = t.triggerAnchorKey != null;
    final isAbst = newKind == TaskKind.abstinence;
    final codep = (anchor || triggerId != null) && !isAbst;
    var r = t.copyWith(
      name: name ?? t.name,
      iconKey: iconKey ?? t.iconKey,
      succ: 0,
      fail: 0,
      streakSince: Dates.today(),
      criteria: _mkCriteria(requirements),
      kind: newKind,
      reward: reward ?? t.reward,
      tau: tau ?? t.tau,
      days: isAbst ? const [0, 1, 2, 3, 4, 5, 6] : days,
      start: (codep || isAbst) ? 0 : start,
      end: (codep || isAbst) ? 23 : end,
      period: (codep || isAbst) ? DomainPeriod.daily : period,
      triggerId: triggerId,
      clearTrigger: !codep,
      windowMinutes: windowMinutes ?? t.windowMinutes,
    );
    if (newKind == TaskKind.measure) {
      r = r.copyWith(
          target: target ?? (t.kind == TaskKind.measure ? t.target : 1));
    }
    if (downgrade) r = r.copyWith(level: t.level > 0 ? t.level - 1 : 0);
    if (codep) {
      final trig = state.taskById(triggerId ?? state.resolveTriggerId(t) ?? '');
      final allowed = trig?.days ?? r.days;
      final clamped = r.days.where(allowed.contains).toList();
      r = r.copyWith(days: clamped.isEmpty ? allowed : clamped);
    }
    updateTask(r);
  }

  /// Settimanale -> giornaliera (il log resta valido, cambia la valutazione).
  void convertToDaily(Task t) =>
      updateTask(t.copyWith(period: DomainPeriod.daily));

  /// Check -> mantenimento. Lo streak riparte (i valori del log si invertono
  /// di significato tra i due tipi). Richiede almeno un criterio.
  void convertToMaintenance(Task t) {
    if (t.kind != TaskKind.complete || t.criteria.isEmpty) return;
    updateTask(t.copyWith(
      kind: TaskKind.maintenance,
      succ: 0,
      fail: 0,
      streakSince: Dates.today(),
    ));
  }

  void archiveTask(Task t) => updateTask(t.copyWith(archived: true));

  /// Riabilita una task archiviata, ripartendo da zero (streak fresco e foglio
  /// pulito sulla ruggine: il fold riparte da oggi).
  void unarchiveTask(Task t) => updateTask(t.copyWith(
        archived: false,
        succ: 0,
        fail: 0,
        streakSince: Dates.today(),
        rust: 0,
        rustSince: Dates.today(),
      ));

  /// Nasconde una task dalla Home per il giorno corrente (swipe).
  void hideTaskToday(String taskId) {
    final today = Dates.key(Dates.today());
    final list = state.hiddenDay == today ? [...state.hidden] : <String>[];
    if (!list.contains(taskId)) list.add(taskId);
    _write(state.copyWith(hiddenDay: today, hidden: list));
  }

  void showHiddenToday() => _write(
      state.copyWith(hiddenDay: Dates.key(Dates.today()), hidden: const []));

  // ---- Review di ieri ----
  /// Applica la review: delta dei punti DIMEZZATO; lo streak si puo' salvare
  /// (gli "add" entrano nel log) ma non si spezza (le rimozioni non lo toccano).
  void applyReview(Map<String, double> proposed) {
    final y = Dates.addDays(Dates.today(), -1);
    final key = Dates.key(y);
    final tasks = state.tasksFor(y);

    // stato proposto (copia del log con i valori proposti per ieri)
    final propLog = _deepLog(state);
    final propDay = Map<String, double>.from(propLog[key] ?? const {});
    for (final t in tasks) {
      if (proposed.containsKey(t.id)) propDay[t.id] = proposed[t.id]!;
    }
    propLog[key] = propDay;
    final proposedData = state.copyWith(log: propLog);

    var originalBase = 0.0, proposedBase = 0.0;
    for (final t in tasks) {
      originalBase += state.taskPoints(t, y);
      proposedBase += proposedData.taskPoints(t, y);
    }
    final sealedPts = originalBase + (proposedBase - originalBase) * 0.5;

    // log finale: scrivo il valore rivisto per ogni task toccata, cosi' un
    // fallimento segnalato in review spezza davvero lo streak (e un recupero
    // lo salva). I punti restano a meta' delta (vedi sealedPts).
    final finalLog = _deepLog(state);
    final finalDay = Map<String, double>.from(finalLog[key] ?? const {});
    for (final t in tasks) {
      if (proposed.containsKey(t.id)) finalDay[t.id] = proposed[t.id]!;
    }
    finalLog[key] = finalDay;

    final ledger = Map<String, double>.from(state.ledger)..[key] = sealedPts;
    final ledgerPct = Map<String, int>.from(state.ledgerPct);
    final expR = state.expectedPointsFor(y);
    ledgerPct[key] = expR > 0
        ? (sealedPts * (1 + state.dayBonusFraction(y)) / expR * 100).round()
        : 0;
    final reviewed = {...state.reviewed, key};
    _write(state.copyWith(
        log: finalLog,
        ledger: ledger,
        ledgerPct: ledgerPct,
        reviewed: reviewed));
  }

  /// Salta la review: sigilla ieri com'era (nessuna correzione).
  void skipReview() {
    final key = Dates.key(Dates.addDays(Dates.today(), -1));
    final b = _basePoints(state, key);
    final day = Dates.parse(key);
    final ledger = Map<String, double>.from(state.ledger)..[key] = b;
    final ledgerPct = Map<String, int>.from(state.ledgerPct);
    final exp = state.expectedPointsFor(day);
    ledgerPct[key] = exp > 0
        ? (b * (1 + state.dayBonusFraction(day)) / exp * 100).round()
        : 0;
    _write(state.copyWith(
        ledger: ledger,
        ledgerPct: ledgerPct,
        reviewed: {...state.reviewed, key}));
  }

  // --- Task -----------------------------------------------------------------

  void addTask(Task task) => _write(state.copyWith(tasks: [
        ...state.tasks,
        task.copyWith(
          streakSince: task.streakSince ?? Dates.today(),
          createdOn: task.createdOn ?? Dates.today(),
          editableUntil: task.editableUntil ??
              DateTime.now().add(const Duration(hours: 12)),
        ),
      ]));

  /// Nome e icona si cambiano SEMPRE, anche fuori dalla finestra di edit
  /// (non toccano condizioni/finestra, quindi non vanno gatati da editable).
  void renameTask(Task t, {required String name, required String iconKey}) =>
      updateTask(t.copyWith(name: name, iconKey: iconKey));

  void updateTask(Task task) => _write(
        state.copyWith(
          tasks: [
            for (final t in state.tasks) if (t.id == task.id) task else t,
          ],
        ),
      );

  void deleteTask(String taskId) => _write(
        state.copyWith(
          tasks: state.tasks.where((t) => t.id != taskId).toList(),
          coreIds: state.coreIds.where((id) => id != taskId).toList(),
          places: [
            for (final p in state.places)
              p.copyWith(taskIds: p.taskIds.where((id) => id != taskId).toList()),
          ],
        ),
      );

  // --- Core Session ---------------------------------------------------------

  void addToCore(String taskId) {
    if (state.coreIds.contains(taskId)) return;
    _write(state.copyWith(coreIds: [...state.coreIds, taskId]));
  }

  void removeFromCore(String taskId) => _write(
        state.copyWith(
          coreIds: state.coreIds.where((id) => id != taskId).toList(),
        ),
      );

  void toggleCore(String taskId) =>
      state.coreIds.contains(taskId) ? removeFromCore(taskId) : addToCore(taskId);

  // --- Ambienti -------------------------------------------------------------

  void addPlace(Place place) =>
      _write(state.copyWith(places: [...state.places, place]));

  /// Aggiunge una task a un ambiente (dedup). Se e' codipendente, trascina
  /// anche il trigger, cosi' la dipendente puo' sbloccarsi davvero.
  void addTaskToPlace(String placeId, String taskId, {String? alsoTrigger}) {
    _write(state.copyWith(
      places: [
        for (final p in state.places)
          if (p.id == placeId)
            p.copyWith(
              taskIds: <String>{
                ...p.taskIds,
                taskId,
                if (alsoTrigger != null &&
                    !(p.useCore && state.isCore(alsoTrigger)))
                  alsoTrigger,
              }.toList(),
            )
          else
            p,
      ],
    ));
  }

  void updatePlace(Place place) => _write(
        state.copyWith(
          places: [
            for (final p in state.places) if (p.id == place.id) place else p,
          ],
        ),
      );

  void deletePlace(String placeId) {
    final next = state.copyWith(
      places: state.places.where((p) => p.id != placeId).toList(),
    );
    _write(state.activePlaceId == placeId
        ? next.copyWith(clearActivePlace: true)
        : next);
  }

  void activatePlace(String placeId) =>
      _write(state.copyWith(activePlaceId: placeId));

  void clearActivePlace() => _write(state.copyWith(clearActivePlace: true));

  // --- Pacchetti (sistemi di task pre-confezionati) -------------------------

  /// Installa un pack: crea le task vere con id freschi, rimappa le
  /// codipendenze interne (triggerKey -> nuovo id) e le marca con packId.
  void applyPack(HabitPack pack) {
    if (state.appliedPackIds.contains(pack.id)) return;
    final lang = ref.read(localeProvider);
    final today = Dates.today();
    final editUntil = DateTime.now().add(const Duration(hours: 12));
    final ids = {for (final s in pack.seeds) s.localKey: newId()};
    final newTasks = <Task>[];
    for (final s in pack.seeds) {
      final isCodep = s.triggerAnchorKey != null;
      newTasks.add(Task(
        id: ids[s.localKey]!,
        name: s.name(lang),
        iconKey: s.iconKey,
        description: '',
        days: s.days,
        criteria: _mkCriteria([for (final c in s.criteria) c(lang)]),
        kind: s.kind,
        reward: s.reward,
        target: s.target,
        start: isCodep ? 0 : s.start,
        end: isCodep ? 23 : s.end,
        period: DomainPeriod.daily,
        tau: 14,
        // Codipendenza per ancora (dinamica, cross-pack): niente id fisso.
        triggerAnchorKey: s.triggerAnchorKey,
        anchorKey: s.anchorKey,
        windowMinutes: s.windowMinutes,
        packId: pack.id,
        packSeedKey: s.localKey,
        level: 0,
        streak: 0,
        createdOn: today,
        streakSince: today,
        editableUntil: editUntil,
      ));
    }
    _write(state.copyWith(
      tasks: [...state.tasks, ...newTasks],
      pausedPackIds:
          state.pausedPackIds.where((id) => id != pack.id).toSet(),
    ));
  }

  /// Rimuove interamente un pack (tutte le sue task).
  void removePack(String packId) {
    final remaining = state.tasks.where((t) => t.packId != packId).toList();
    final remIds = remaining.map((t) => t.id).toSet();
    final ap = {
      for (final e in state.anchorPrimary.entries)
        if (remIds.contains(e.value)) e.key: e.value
    };
    _write(state.copyWith(
      tasks: remaining,
      pausedPackIds: state.pausedPackIds.where((id) => id != packId).toSet(),
      anchorPrimary: ap,
    ));
  }

  /// Imposta quale task e' primaria per un'ancora (scelta dell'utente nel
  /// dialog di conflitto). Le altre task con lo stesso anchorKey si sopprimono.
  void setAnchorPrimary(String anchorKey, String taskId) {
    _write(state.copyWith(
      anchorPrimary: {...state.anchorPrimary, anchorKey: taskId},
    ));
  }

  /// Sospende/riattiva un pack senza perderne lo stato (toggle on/off).
  void togglePackPaused(String packId) {
    final paused = {...state.pausedPackIds};
    if (!paused.remove(packId)) paused.add(packId);
    _write(state.copyWith(pausedPackIds: paused));
  }

  /// Upgrade PRE-SCRIPTATO di una task di pack: applica il passo gia' deciso
  /// per il livello attuale. Insegna come evolvere (frequenza/finestra/qualita').
  void applyPackUpgrade(Task t) {
    final seed = packSeed(t.packId ?? '', t.packSeedKey);
    if (seed == null || t.level >= seed.upgrades.length) return;
    final lang = ref.read(localeProvider);
    final step = seed.upgrades[t.level];
    final nextLevel = t.level + 1;
    var up = t.copyWith(
      level: nextLevel,
      peakLevel: nextLevel > t.peakLevel ? nextLevel : t.peakLevel,
      succ: 0,
      fail: 0,
      streakSince: Dates.today(),
      editableUntil: DateTime.now().add(const Duration(hours: 12)),
      levelHistory: [...t.levelHistory, _levelSnapshot(t)],
      criteria: step.requirements != null
          ? _mkCriteria([for (final r in step.requirements!) r(lang)])
          : t.criteria,
      days: step.days ?? t.days,
      start: step.start ?? t.start,
      end: step.end ?? t.end,
      period: step.period ?? t.period,
      windowMinutes: step.windowMinutes ?? t.windowMinutes,
    );
    if (step.toNumber && t.kind == TaskKind.complete) {
      up = up.copyWith(kind: TaskKind.measure, target: step.target ?? 1);
    } else if (step.target != null) {
      up = up.copyWith(target: step.target);
    }
    updateTask(up);
  }

  // --- Esecuzione giornaliera ----------------------------------------------

  void setValue(Task task, double value, {DateTime? day}) {
    final when = day ?? DateTime.now();
    final key = Dates.key(when);
    final v = value < 0 ? 0.0 : value;
    final log = {for (final e in state.log.entries) e.key: {...e.value}};
    final entry = log.putIfAbsent(key, () => <String, double>{});
    final old = entry[task.id] ?? 0.0;
    entry[task.id] = v;

    final isTrig = task.kind == TaskKind.complete || task.kind == TaskKind.measure;
    bool trigDone(double x) =>
        task.kind == TaskKind.complete ? x > 0 : x >= task.target;
    final wasDone = isTrig && trigDone(old);
    final isDone = isTrig && trigDone(v);

    // Fix: se un trigger passa da fatto -> non fatto, decheck a CASCATA le
    // dipendenti (prima restavano "spuntate ma spente", ambiguo).
    if (wasDone && !isDone) {
      for (final dep in state.tasks) {
        if (dep.id == task.id || !dep.isCodependent) continue;
        if (state.resolveTriggerId(dep) != task.id) continue;
        if ((entry[dep.id] ?? 0) > 0) entry[dep.id] = 0.0;
      }
    }

    // Finestra codipendenti: parte dal PRIMO check e NON si sposta ne' si
    // azzera con uncheck/recheck (niente estensione furba della finestra).
    var doneAt = state.doneAt;
    if (isTrig && isDone) {
      final isToday = key == Dates.key(Dates.today());
      final map = {for (final e in state.doneAt.entries) e.key: {...e.value}};
      final dayMap = map.putIfAbsent(key, () => <String, int>{});
      dayMap[task.id] ??=
          isToday ? DateTime.now().hour * 60 + DateTime.now().minute : 0;
      doneAt = map;
    }
    _write(state.copyWith(log: log, doneAt: doneAt));
  }

  /// Mantenimento: accende/spegne il bit della condizione i (0 = intatta).
  void toggleMaintenanceCondition(Task task, int index, {DateTime? day}) {
    final cur = state.valueOf(task, day ?? DateTime.now()).toInt();
    final bit = 1 << index;
    final next = (cur & bit) != 0 ? cur & ~bit : cur | bit;
    setValue(task, next.toDouble(), day: day);
  }

  /// Astinenza: alterna pulito (0) / ricaduta (1) per il giorno.
  void toggleAbstinence(Task task, {DateTime? day}) {
    final cur = state.valueOf(task, day ?? DateTime.now());
    setValue(task, cur == 0 ? 1 : 0, day: day);
  }

  void toggleDone(Task task, {DateTime? day}) {
    final current = state.valueOf(task, day ?? DateTime.now());
    setValue(task, current > 0 ? 0 : 1, day: day);
  }

  void bump(Task task, double delta, {DateTime? day}) {
    final current = state.valueOf(task, day ?? DateTime.now());
    final next = ((current + delta) * 2).round() / 2;
    setValue(task, next < 0 ? 0 : next, day: day);
  }

  // --- Livelli e vista ------------------------------------------------------

  void acceptLevelUp(Task task) {
    final next = task.level + 1;
    updateTask(task.copyWith(
      level: next,
      peakLevel: next > task.peakLevel ? next : task.peakLevel,
      streak: 0,
    ));
  }

  void dismissLevelUp(Task task) => _write(
        state.copyWith(dismissedLevelUps: [...state.dismissedLevelUps, task.id]),
      );

  /// Conferma la presenza di oggi senza spuntare task (per chi ha solo
  /// mantenimenti): segna il giorno come presente cosi' lo scoring lo valuta.
  void confirmToday() {
    final k = Dates.key(Dates.today());
    if (state.presentDays.contains(k)) return;
    _write(state.copyWith(presentDays: {...state.presentDays, k}));
  }

  void setRange(TrendRange range) => _write(state.copyWith(range: range));

  // --- Primo utilizzo -------------------------------------------------------

  void setStage(OnboardingStage stage) =>
      _write(state.copyWith(onboarding: state.onboarding.copyWith(stage: stage)));

  void finishOnboarding() =>
      _write(state.copyWith(onboarding: OnboardingState.finished));

  /// Debug: rigioca il tutorial da capo (richiede modalita' zero per comparire).
  void restartOnboarding() =>
      _write(state.copyWith(onboarding: OnboardingState.start));

  void markEducation({bool? criteria, bool? complete, bool? measure}) => _write(
        state.copyWith(
          onboarding: state.onboarding.copyWith(
            criteriaSeen: criteria,
            completeSeen: complete,
            measureSeen: measure,
          ),
        ),
      );
}


/// Tema selezionato (palette WayColors), persistito.
final themeProvider =
    NotifierProvider<ThemeController, WayColors>(ThemeController.new);

class ThemeController extends Notifier<WayColors> {
  static const _key = 'way_theme_id';

  @override
  WayColors build() {
    final id = ref.read(prefsProvider).getString(_key) ?? 'neon'; // brand: come la landing
    return WayColors.byId(id);
  }

  void setId(String id) {
    ref.read(prefsProvider).setString(_key, id);
    state = WayColors.byId(id);
  }
}

/// Servizio notifiche (istanza inizializzata in main).
final notificationsProvider = Provider<NotificationService>(
  (ref) => throw UnimplementedError('notificationsProvider va sovrascritto in main()'),
);

/// Filtro selezionato nella Home (sessione, non persistito).
/// Id delle card attualmente espanse in Home (mostrano la barra upgrade).
final expandedCardsProvider = StateProvider<Set<String>>((ref) => <String>{});

final homeFilterProvider =
    StateProvider<HomeFilter>((ref) => HomeFilter.disponibili);

final localeProvider =
    NotifierProvider<LocaleController, AppLang>(LocaleController.new);

class LocaleController extends Notifier<AppLang> {
  static const _key = 'way.locale';

  @override
  AppLang build() {
    final v = ref.read(prefsProvider).getString(_key);
    return AppLang.values.firstWhere(
      (l) => l.name == v,
      orElse: () => AppLang.it,
    );
  }

  void set(AppLang lang) {
    ref.read(prefsProvider).setString(_key, lang.name);
    state = lang;
  }
}
