import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../state/providers.dart';
import 'premium_config.dart';

/// Esito di un acquisto, gia' tradotto per la UI.
enum PurchaseOutcome { success, cancelled, pending, failed }

/// Stato premium dell'utente. Una sola domanda conta per il resto dell'app:
/// [isPremium]. A paywall spento e' sempre vera (nessun limite).
class PremiumState {
  const PremiumState({
    required this.paywallEnabled,
    this.entitled = false,
    this.simulated = false,
    this.storeReady = false,
    this.loading = false,
    this.offering,
  });

  /// Paywall attivo (flag di build o override sviluppatore).
  final bool paywallEnabled;

  /// Entitlement "premium" attivo secondo RevenueCat (o l'ultima risposta
  /// salvata, finche' lo store non risponde).
  final bool entitled;

  /// Premium simulato dal menu sviluppatore (per provare senza acquisti).
  final bool simulated;

  /// SDK configurato: si puo' comprare.
  final bool storeReady;

  /// Offerte in caricamento.
  final bool loading;

  /// Offering corrente di RevenueCat (mensile, annuale, a vita).
  final Offering? offering;

  bool get isPremium => !paywallEnabled || entitled || simulated;

  Package? get monthly => offering?.monthly;
  Package? get annual => offering?.annual;
  Package? get lifetime => offering?.lifetime;

  PremiumState copyWith({
    bool? paywallEnabled,
    bool? entitled,
    bool? simulated,
    bool? storeReady,
    bool? loading,
    Offering? offering,
  }) =>
      PremiumState(
        paywallEnabled: paywallEnabled ?? this.paywallEnabled,
        entitled: entitled ?? this.entitled,
        simulated: simulated ?? this.simulated,
        storeReady: storeReady ?? this.storeReady,
        loading: loading ?? this.loading,
        offering: offering ?? this.offering,
      );
}

final premiumProvider =
    NotifierProvider<PremiumController, PremiumState>(PremiumController.new);

/// Scorciatoia: l'unico controllo che serve per sbloccare i limiti.
final isPremiumProvider =
    Provider<bool>((ref) => ref.watch(premiumProvider).isPremium);

class PremiumController extends Notifier<PremiumState> {
  static const _kEnabledOverride = 'premium.paywall_override';
  static const _kSimulated = 'premium.simulated';
  static const _kCachedEntitled = 'premium.cached_entitled';

  bool _configured = false;

  @override
  PremiumState build() {
    final prefs = ref.read(prefsProvider);
    final enabled =
        prefs.getBool(_kEnabledOverride) ?? kPaywallEnabledByDefault;
    final s = PremiumState(
      paywallEnabled: enabled,
      // Offline o prima della risposta dello store: vale l'ultimo stato noto,
      // cosi' chi ha pagato non vede limiti all'avvio.
      entitled: prefs.getBool(_kCachedEntitled) ?? false,
      simulated: prefs.getBool(_kSimulated) ?? false,
    );
    if (enabled) Future.microtask(_connect);
    return s;
  }

  static String get _apiKey {
    if (kIsWeb) return '';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => kRevenueCatGoogleKey,
      TargetPlatform.iOS || TargetPlatform.macOS => kRevenueCatAppleKey,
      _ => '',
    };
  }

  /// Configura RevenueCat (una volta) e carica entitlement e offerte.
  /// Senza chiave o su piattaforme non supportate resta tutto spento:
  /// il paywall si apre ma non vende.
  Future<void> _connect() async {
    final key = _apiKey;
    if (key.isEmpty) return;
    try {
      if (!_configured) {
        if (kDebugMode) await Purchases.setLogLevel(LogLevel.debug);
        await Purchases.configure(PurchasesConfiguration(key));
        Purchases.addCustomerInfoUpdateListener(_onCustomerInfo);
        _configured = true;
      }
      state = state.copyWith(storeReady: true, loading: true);
      _onCustomerInfo(await Purchases.getCustomerInfo());
      final offerings = await Purchases.getOfferings();
      state = state.copyWith(offering: offerings.current, loading: false);
    } catch (e) {
      // ignore: avoid_print
      print('WAY RevenueCat non disponibile: $e');
      state = state.copyWith(loading: false);
    }
  }

  void _onCustomerInfo(CustomerInfo info) {
    final active = info.entitlements.active.containsKey(kPremiumEntitlement);
    ref.read(prefsProvider).setBool(_kCachedEntitled, active);
    state = state.copyWith(entitled: active);
  }

  /// Ricarica le offerte (per esempio all'apertura del paywall).
  Future<void> refresh() async {
    if (!state.paywallEnabled) return;
    await _connect();
  }

  Future<PurchaseOutcome> purchase(Package pkg) async {
    try {
      final r = await Purchases.purchase(PurchaseParams.package(pkg));
      _onCustomerInfo(r.customerInfo);
      return state.entitled ? PurchaseOutcome.success : PurchaseOutcome.pending;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      return switch (code) {
        PurchasesErrorCode.purchaseCancelledError => PurchaseOutcome.cancelled,
        PurchasesErrorCode.paymentPendingError => PurchaseOutcome.pending,
        _ => PurchaseOutcome.failed,
      };
    } catch (_) {
      return PurchaseOutcome.failed;
    }
  }

  /// Ripristina gli acquisti (cambio telefono, reinstallazione).
  /// Ritorna true se dopo il ripristino l'utente e' premium.
  Future<bool> restore() async {
    if (!state.storeReady) return false;
    try {
      _onCustomerInfo(await Purchases.restorePurchases());
    } catch (_) {
      return false;
    }
    return state.entitled;
  }

  // --- Strumenti sviluppatore ------------------------------------------------

  void setPaywallEnabled(bool on) {
    ref.read(prefsProvider).setBool(_kEnabledOverride, on);
    state = state.copyWith(paywallEnabled: on);
    if (on) unawaited(_connect());
  }

  void setSimulated(bool on) {
    ref.read(prefsProvider).setBool(_kSimulated, on);
    state = state.copyWith(simulated: on);
  }
}
