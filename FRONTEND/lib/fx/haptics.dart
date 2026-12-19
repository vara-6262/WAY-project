import 'package:flutter/services.dart';

/// Un solo punto per la vibrazione: le schermate dicono COSA e' successo
/// (tocco, conferma, traguardo, avviso), qui si decide come vibrare. Cosi'
/// l'intensita' resta coerente in tutta l'app e un interruttore la spegne.
class WayHaptics {
  const WayHaptics._();

  /// Acceso di default. Lo imposta [hapticsEnabledProvider] all'avvio e
  /// quando l'utente cambia l'interruttore nel Profilo.
  static bool enabled = true;

  /// Scelta in un selettore, cambio scheda, +/- di uno stepper.
  static void tap() {
    if (enabled) HapticFeedback.selectionClick();
  }

  /// Check-in registrato (spunta, valore salvato).
  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  /// Un traguardo: task completata, bonus che sale.
  static void success() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  /// I momenti grandi: giornata chiusa, level up, nuovo record.
  static void celebrate() {
    if (enabled) HapticFeedback.heavyImpact();
  }

  /// Qualcosa va peggio (ruggine che sale, bonus che scende, task infranta):
  /// due colpi leggeri, riconoscibili senza guardare e diversi dalla festa.
  static void warning() {
    if (!enabled) return;
    HapticFeedback.lightImpact();
    Future.delayed(const Duration(milliseconds: 110), () {
      if (enabled) HapticFeedback.lightImpact();
    });
  }
}
