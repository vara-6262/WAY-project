/// Configurazione del modello freemium. Tutto quello che si puo' voler
/// ritoccare (limiti, flag, chiavi, id dei prodotti) sta qui.
///
/// Regola del prodotto: il ciclo base e' completo e gratis (task, check-in,
/// salute, ruggine, level up, pacchetti, astinenze entro il limite). Si paga
/// la profondita', non l'abitudine in se'.
// I limiti sono nullable apposta: null = nessun limite.
// ignore_for_file: unnecessary_nullable_for_final_variable_declarations
library;

/// Interruttore del paywall a build time:
///   flutter run --dart-define=WAY_PAYWALL=true
/// Spento (default) l'app si comporta come prima: nessun limite, nessun
/// paywall. Dal menu sviluppatore si puo' forzare on/off sul dispositivo.
const bool kPaywallEnabledByDefault =
    bool.fromEnvironment('WAY_PAYWALL', defaultValue: false);

/// Chiavi pubbliche dell'SDK RevenueCat (Project settings > API keys).
/// Non sono segreti ma restano fuori dal repo:
///   --dart-define=RC_GOOGLE_API_KEY=goog_xxx --dart-define=RC_APPLE_API_KEY=appl_xxx
const String kRevenueCatGoogleKey =
    String.fromEnvironment('RC_GOOGLE_API_KEY', defaultValue: '');
const String kRevenueCatAppleKey =
    String.fromEnvironment('RC_APPLE_API_KEY', defaultValue: '');

/// Entitlement unico che sblocca tutto. Deve avere lo stesso identificatore
/// nella dashboard RevenueCat, legato ai tre prodotti.
const String kPremiumEntitlement = 'premium';

/// Id dei prodotti su Google Play Console (solo riferimento: l'app li legge
/// dall'offering "default" di RevenueCat, non da qui).
const String kProductMonthly = 'way_premium_monthly';
const String kProductYearly = 'way_premium_yearly';
const String kProductLifetime = 'way_premium_lifetime';

/// Limiti del piano gratuito. `null` = nessun limite.
///
/// I limiti valgono solo per le AGGIUNTE: chi ha gia' piu' roba (backup
/// importato, dati creati prima del paywall) non perde niente.
class FreeLimits {
  const FreeLimits._();

  /// Ambienti creabili.
  static const int? places = 3;

  /// Task esplicite per ambiente (le task del Core non contano).
  static const int? tasksPerPlace = 5;

  /// Task nella Core Session (e' un ambiente sempre acceso: stesso tetto).
  static const int? coreTasks = 5;

  /// Astinenze create dall'utente (quelle dei pacchetti sono gratis).
  static const int? abstinences = 2;

  /// Pacchetti attivi. Restano gratis, inclusi quelli per le dipendenze.
  static const int? packs = null;
}

/// Funzioni premium. Quelle che non esistono ancora hanno gia' l'aggancio:
/// quando nascono basta chiamare `requirePremium(context, ref, feature)`.
enum PremiumFeature {
  unlimitedPlaces,
  unlimitedTasks,
  unlimitedAbstinences,

  /// Trend a 12 mesi e statistiche avanzate.
  longTrends,

  /// "Scoperte" sui dati dell'utente (non ancora implementato).
  insights,

  /// Backup automatico e sincronizzazione tra dispositivi (non ancora
  /// implementato). L'export/import manuale del JSON resta gratis: i dati
  /// sono dell'utente.
  cloudSync,

  /// Widget per la home del telefono (non ancora implementato).
  widgets,

  /// Temi aggiuntivi (non ancora implementato).
  themes,
}

/// Funzioni non ancora disponibili: il paywall le mostra come "in arrivo".
const Set<PremiumFeature> kComingSoon = {
  PremiumFeature.insights,
  PremiumFeature.cloudSync,
  PremiumFeature.widgets,
  PremiumFeature.themes,
};
