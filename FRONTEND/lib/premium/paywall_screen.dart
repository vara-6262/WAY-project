import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../l10n/strings.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'limits.dart';
import 'premium_config.dart';
import 'premium_controller.dart';

/// Apre il paywall. Ritorna true se all'uscita l'utente e' premium.
Future<bool> showPaywall(BuildContext context, WidgetRef ref,
    {PaywallReason reason = PaywallReason.browse}) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => PaywallScreen(reason: reason),
  ));
  return ref.read(premiumProvider).isPremium;
}

/// Punto unico per i limiti: se [block] e' null si procede, altrimenti si
/// apre il paywall col motivo. Ritorna true se si puo' andare avanti.
Future<bool> passLimit(
    BuildContext context, WidgetRef ref, LimitBlock block) async {
  if (block == null) return true;
  return showPaywall(context, ref, reason: block);
}

/// Aggancio per le funzioni premium (anche quelle che ancora non esistono):
/// `if (!await requirePremium(context, ref, PremiumFeature.widgets)) return;`
Future<bool> requirePremium(
    BuildContext context, WidgetRef ref, PremiumFeature feature) async {
  if (ref.read(premiumProvider).isPremium) return true;
  return showPaywall(context, ref, reason: PaywallReason.feature);
}

enum _Plan { annual, monthly, lifetime }

class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key, this.reason = PaywallReason.browse});

  final PaywallReason reason;

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  _Plan _plan = _Plan.annual;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(premiumProvider.notifier).refresh());
  }

  String? _reasonText(S s) => switch (widget.reason) {
        PaywallReason.places => s.limitPlaces(FreeLimits.places ?? 0),
        PaywallReason.tasksPerPlace =>
          s.limitTasksPerPlace(FreeLimits.tasksPerPlace ?? 0),
        PaywallReason.coreTasks => s.limitCore(FreeLimits.coreTasks ?? 0),
        PaywallReason.abstinences =>
          s.limitAbstinences(FreeLimits.abstinences ?? 0),
        PaywallReason.feature => s.limitFeature,
        PaywallReason.browse => null,
      };

  Package? _selected(PremiumState st) => switch (_plan) {
        _Plan.annual => st.annual,
        _Plan.monthly => st.monthly,
        _Plan.lifetime => st.lifetime,
      };

  Future<void> _buy(Package pkg) async {
    setState(() => _busy = true);
    final out = await ref.read(premiumProvider.notifier).purchase(pkg);
    if (!mounted) return;
    setState(() => _busy = false);
    final s = context.s;
    switch (out) {
      case PurchaseOutcome.success:
        showToast(context, s.premiumThanks);
        Navigator.of(context).pop();
      case PurchaseOutcome.pending:
        showToast(context, s.purchasePending);
      case PurchaseOutcome.failed:
        showToast(context, s.purchaseFailed);
      case PurchaseOutcome.cancelled:
        break;
    }
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    final ok = await ref.read(premiumProvider.notifier).restore();
    if (!mounted) return;
    setState(() => _busy = false);
    showToast(context, ok ? context.s.premiumThanks : context.s.nothingToRestore);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final st = ref.watch(premiumProvider);
    final reason = _reasonText(s);
    final pkg = _selected(st);
    final hasPlans =
        st.annual != null || st.monthly != null || st.lifetime != null;

    return Scaffold(
      backgroundColor: c.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: Icon(Icons.close_rounded, color: c.inkSoft),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 16),
                children: [
                  Text(s.premiumEyebrow,
                      style: WayFonts.label(color: c.accent, size: 10.5)),
                  const SizedBox(height: 8),
                  Text(s.premiumTitle,
                      style: WayFonts.display(size: 26, color: c.ink)),
                  const SizedBox(height: 10),
                  Text(s.premiumSub,
                      style: WayFonts.ui(size: 13.5, color: c.inkSoft)),
                  if (reason != null) ...[
                    const SizedBox(height: 14),
                    _ReasonBox(reason),
                  ],
                  const SizedBox(height: 16),
                  _Perk(Icons.place_outlined, s.perkPlaces),
                  _Perk(Icons.checklist_rounded, s.perkTasks),
                  _Perk(Icons.block_outlined, s.perkAbstinences),
                  _Perk(Icons.insights_outlined, s.perkTrends),
                  _Perk(Icons.auto_awesome_outlined, s.perkInsights,
                      soon: kComingSoon.contains(PremiumFeature.insights)),
                  _Perk(Icons.cloud_sync_outlined, s.perkSync,
                      soon: kComingSoon.contains(PremiumFeature.cloudSync)),
                  _Perk(Icons.widgets_outlined, s.perkWidgets,
                      soon: kComingSoon.contains(PremiumFeature.widgets)),
                  const SizedBox(height: 12),
                  if (st.loading && !hasPlans)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: c.accent),
                        ),
                      ),
                    )
                  else if (!hasPlans)
                    _ReasonBox(s.storeUnavailable)
                  else ...[
                    if (st.annual != null)
                      _PlanCard(
                        title: s.planYearly,
                        price: st.annual!.storeProduct.priceString,
                        sub: st.annual!.storeProduct.pricePerMonthString != null
                            ? s.perMonth(
                                st.annual!.storeProduct.pricePerMonthString!)
                            : null,
                        badge: s.bestValue,
                        selected: _plan == _Plan.annual,
                        onTap: () => setState(() => _plan = _Plan.annual),
                      ),
                    if (st.monthly != null)
                      _PlanCard(
                        title: s.planMonthly,
                        price: st.monthly!.storeProduct.priceString,
                        selected: _plan == _Plan.monthly,
                        onTap: () => setState(() => _plan = _Plan.monthly),
                      ),
                    if (st.lifetime != null)
                      _PlanCard(
                        title: s.planLifetime,
                        price: st.lifetime!.storeProduct.priceString,
                        sub: s.planLifetimeSub,
                        selected: _plan == _Plan.lifetime,
                        onTap: () => setState(() => _plan = _Plan.lifetime),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PrimaryButton(
                    label: s.premiumContinue,
                    onPressed:
                        (_busy || pkg == null) ? null : () => _buy(pkg),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: (_busy || !st.storeReady) ? null : _restore,
                    child: Text(s.restorePurchases,
                        style: WayFonts.ui(
                            size: 12.5,
                            weight: FontWeight.w600,
                            color: c.inkSoft)),
                  ),
                  Text(
                    s.premiumLegal,
                    textAlign: TextAlign.center,
                    style: WayFonts.ui(size: 11, color: c.inkFaint),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReasonBox extends StatelessWidget {
  const _ReasonBox(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(left: BorderSide(color: c.accent, width: 2)),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
      ),
      child: Text(text, style: WayFonts.ui(size: 12.5, color: c.ink)),
    );
  }
}

class _Perk extends StatelessWidget {
  const _Perk(this.icon, this.text, {this.soon = false});

  final IconData icon;
  final String text;
  final bool soon;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: c.accentTint,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 16, color: c.accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text,
              style: WayFonts.ui(
                  size: 13,
                  weight: FontWeight.w600,
                  color: soon ? c.inkSoft : c.ink)),
        ),
        if (soon) Pill(context.s.comingSoon, fg: c.inkFaint, bg: c.surface2),
      ]),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.selected,
    required this.onTap,
    this.sub,
    this.badge,
  });

  final String title;
  final String price;
  final String? sub;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? c.accentTint : c.surface2,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              border: Border.all(
                  color: selected ? c.accent : c.line,
                  width: selected ? 1.5 : 1),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 20,
                color: selected ? c.accent : c.inkFaint,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                      Text(title,
                          style: WayFonts.ui(
                              size: 14,
                              weight: FontWeight.w800,
                              color: c.ink)),
                      if (badge != null)
                        Pill(badge!, fg: c.accentInk, bg: c.accent),
                    ]),
                    if (sub != null) ...[
                      const SizedBox(height: 2),
                      Text(sub!,
                          style: WayFonts.ui(size: 11.5, color: c.inkFaint)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(price,
                  textAlign: TextAlign.right,
                  style: WayFonts.mono(
                      size: 12,
                      weight: FontWeight.w700,
                      color: selected ? c.ink : c.inkSoft)),
            ]),
          ),
        ),
      ),
    );
  }
}
