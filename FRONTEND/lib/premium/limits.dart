import '../models/app_data.dart';
import '../models/models.dart';
import 'premium_config.dart';

/// Perche' si apre il paywall: il limite toccato (o la funzione richiesta).
enum PaywallReason {
  places,
  tasksPerPlace,
  coreTasks,
  abstinences,
  feature,
  browse,
}

/// Esito di un controllo: null = via libera, altrimenti il motivo del blocco.
typedef LimitBlock = PaywallReason?;

/// Controlli puri sui limiti del piano gratuito. Non sanno nulla di acquisti:
/// chi li chiama passa [premium] (vero anche a paywall spento).
class Limits {
  const Limits._();

  static bool _over(int? max, int current, int adding) =>
      max != null && current + adding > max;

  /// Si puo' creare un nuovo ambiente?
  static LimitBlock addPlace(AppData d, {required bool premium}) {
    if (premium) return null;
    return _over(FreeLimits.places, d.places.length, 1)
        ? PaywallReason.places
        : null;
  }

  /// Si possono avere [count] task esplicite in un ambiente? Si usa nel
  /// wizard dell'ambiente, dove la selezione cresce un passo alla volta.
  /// [before] e' quante ne aveva gia' salvate: si puo' sempre scendere.
  static LimitBlock placeSelection(int count,
      {required bool premium, int before = 0}) {
    if (premium || FreeLimits.tasksPerPlace == null) return null;
    if (count <= FreeLimits.tasksPerPlace!) return null;
    return count > before ? PaywallReason.tasksPerPlace : null;
  }

  /// Si possono aggiungere [adding] task a un ambiente esistente?
  static LimitBlock addToPlace(Place p, {required bool premium, int adding = 1}) {
    if (premium) return null;
    return _over(FreeLimits.tasksPerPlace, p.taskIds.length, adding)
        ? PaywallReason.tasksPerPlace
        : null;
  }

  /// Si possono aggiungere [adding] task alla Core Session?
  static LimitBlock addToCore(AppData d, {required bool premium, int adding = 1}) {
    if (premium) return null;
    return _over(FreeLimits.coreTasks, d.coreIds.length, adding)
        ? PaywallReason.coreTasks
        : null;
  }

  /// Astinenze create dall'utente e ancora vive. Quelle dei pacchetti non
  /// contano: i pacchetti (anche per le dipendenze) restano gratis.
  static int abstinenceCount(AppData d, {String? exceptTaskId}) => d.tasks
      .where((t) =>
          t.id != exceptTaskId &&
          !t.archived &&
          t.packId == null &&
          t.kind == TaskKind.abstinence)
      .length;

  /// Si puo' creare (o trasformare in) un'astinenza? [exceptTaskId] e' la task
  /// che si sta modificando, che non conta contro se stessa.
  static LimitBlock addAbstinence(AppData d,
      {required bool premium, String? exceptTaskId}) {
    if (premium) return null;
    return _over(FreeLimits.abstinences,
            abstinenceCount(d, exceptTaskId: exceptTaskId), 1)
        ? PaywallReason.abstinences
        : null;
  }
}
