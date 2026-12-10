import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/glyphs.dart';
import '../l10n/strings.dart';
import '../models/app_data.dart';
import '../models/models.dart';
import '../models/sabus_scoring.dart';
import '../theme/way_colors.dart';
import '../theme/way_theme.dart';
import '../widgets/common.dart';
import 'fx_controller.dart';
import 'fx_overlays.dart';
import 'reward_layer.dart';

/// Il momento dello sblocco: quando una task diventa pronta a salire di
/// livello (soglia piena o anticipato) si apre un cartellino a centro
/// schermo che non sparisce da solo. Stesso linguaggio del cartellino di
/// riconoscimento (masse fluide, LVn -> LVn+1), ma con un medaglione che
/// pulsa, i motivi dello sblocco e l'azione per salire subito.
Future<void> showLevelUpUnlocked(
  BuildContext context, {
  required AppData data,
  required Task task,
  required bool early,
  required VoidCallback onLevelUp,
}) {
  final s = context.s;
  final reasons = <String>[];
  String? footnote;
  if (early) {
    final p = data.earlyUpgradeProgress(task);
    reasons.add(s.reasonHealthDays(p.need));
    switch (p.margin) {
      case EarlyMargin.overTarget:
        reasons.add(s.reasonOverTarget);
      case EarlyMargin.window:
        reasons.add(s.reasonWindow);
      case EarlyMargin.overOrWindow:
        reasons.add(s.reasonOverOrWindow);
      case EarlyMargin.none:
        break;
    }
    footnote = s.earlyOrWait(data.upgradeRemaining(task));
  } else {
    reasons.add(s.reasonStandard(data.upgradeThreshold(task)));
  }

  HapticFeedback.heavyImpact();

  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: s.ctaLater,
    barrierColor: Colors.black.withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 420),
    pageBuilder: (ctx, _, __) => LevelUpUnlockedCard(
      task: task,
      early: early,
      reasons: reasons,
      footnote: footnote,
      onLevelUp: () {
        Navigator.of(ctx).pop();
        onLevelUp();
      },
      onLater: () => Navigator.of(ctx).pop(),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final a = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return FadeTransition(
        opacity: CurvedAnimation(parent: anim, curve: Curves.easeOut),
        child: ScaleTransition(
            scale: Tween(begin: 0.82, end: 1.0).animate(a), child: child),
      );
    },
  );
}

class LevelUpUnlockedCard extends StatefulWidget {
  const LevelUpUnlockedCard({
    super.key,
    required this.task,
    required this.early,
    required this.reasons,
    required this.onLevelUp,
    required this.onLater,
    this.footnote,
  });

  final Task task;
  final bool early;
  final List<String> reasons;
  final String? footnote;
  final VoidCallback onLevelUp;
  final VoidCallback onLater;

  @override
  State<LevelUpUnlockedCard> createState() => _LevelUpUnlockedCardState();
}

class _LevelUpUnlockedCardState extends State<LevelUpUnlockedCard>
    with TickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// Coriandoli propri, sopra la velatura del dialogo: quelli della Shell
  /// resterebbero sotto.
  final FxController _confetti = FxController();
  final GlobalKey _medalKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    void burst(int count, double power, double spread) {
      if (!mounted) return;
      final box = _medalKey.currentContext?.findRenderObject() as RenderBox?;
      final size = MediaQuery.of(context).size;
      final origin = box != null && box.hasSize
          ? box.localToGlobal(box.size.center(Offset.zero))
          : Offset(size.width / 2, size.height * 0.36);
      _confetti.burst(
          FxBurst(origin: origin, count: count, power: power, spread: spread));
    }

    Future.delayed(
        const Duration(milliseconds: 300), () => burst(34, 440, 2.6));
    Future.delayed(
        const Duration(milliseconds: 650), () => burst(18, 360, 3.0));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.of(context).disableAnimations;
    if (reduced) {
      _drift.stop();
      _pulse.value = 0.35;
    } else {
      if (!_drift.isAnimating) _drift.repeat();
      if (!_pulse.isAnimating) _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    _pulse.dispose();
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = context.s;
    final t = widget.task;
    // Anticipato: verde "facile" (la task e' gia' tua); pieno: accento.
    final tone = widget.early ? c.easy : c.accent;
    return Stack(children: [
      SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Material(
              type: MaterialType.transparency,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: tone.withValues(alpha: 0.45)),
                    ),
                    child: Stack(children: [
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _drift,
                          builder: (_, __) => CustomPaint(
                            painter: FluidBlobPainter(
                              t: _drift.value,
                              a: tone,
                              b: c.media,
                              d: c.accentSoft,
                              scrim: c.surface,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              (widget.early
                                      ? s.unlockEyebrowEarly
                                      : s.unlockEyebrow)
                                  .toUpperCase(),
                              style: WayFonts.mono(
                                size: 9,
                                weight: FontWeight.w700,
                                color: tone,
                                letterSpacing: 1.8,
                              ),
                            ),
                            const SizedBox(height: 16),
                            _medallion(c, tone, t),
                            const SizedBox(height: 16),
                            _levelSwap(c, tone, t),
                            const SizedBox(height: 8),
                            Text(
                              s.unlockTitle(t.name),
                              textAlign: TextAlign.center,
                              style: WayFonts.display(size: 17, color: c.ink),
                            ),
                            const SizedBox(height: 14),
                            for (final r in widget.reasons) _reason(c, tone, r),
                            if (widget.footnote != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                widget.footnote!,
                                textAlign: TextAlign.center,
                                style: WayFonts.ui(
                                    size: 11.5, color: c.inkSoft, height: 1.35),
                              ),
                            ],
                            const SizedBox(height: 18),
                            SizedBox(
                              width: double.infinity,
                              child: PrimaryButton(
                                label: s.ctaLevelUp,
                                icon: Icons.trending_up,
                                color: tone,
                                foreground:
                                    widget.early ? c.surface : c.accentInk,
                                onPressed: widget.onLevelUp,
                              ),
                            ),
                            const SizedBox(height: 4),
                            GhostButton(
                                label: s.ctaLater, onPressed: widget.onLater),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned.fill(child: RewardLayer(controller: _confetti)),
    ]);
  }

  /// Icona della task in un disco pieno, con due onde che si allargano a
  /// turno: il segnale "qualcosa e' pronto".
  Widget _medallion(WayColors c, Color tone, Task t) {
    return SizedBox(
      key: _medalKey,
      width: 112,
      height: 112,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (_, __) => CustomPaint(
          painter: _RipplePainter(progress: _pulse.value, color: tone),
          child: Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: tone,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: tone.withValues(alpha: 0.45),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: Icon(taskIcon(t.iconKey),
                  size: 30, color: widget.early ? c.surface : c.accentInk),
            ),
          ),
        ),
      ),
    );
  }

  Widget _levelSwap(WayColors c, Color tone, Task t) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text('LV${t.level}',
            style: WayFonts.display(size: 22, color: c.inkFaint)),
        const SizedBox(width: 10),
        Icon(Icons.arrow_forward_rounded, size: 16, color: tone),
        const SizedBox(width: 10),
        Text(
          'LV${t.level + 1}',
          style: WayFonts.display(
            size: 40,
            weight: FontWeight.w800,
            color: tone,
            height: 0.95,
            letterSpacing: -1.8,
          ),
        ),
      ],
    );
  }

  Widget _reason(WayColors c, Color tone, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: tone.withValues(alpha: 0.18),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.check_rounded, size: 12, color: tone),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(text,
              style: WayFonts.ui(
                  size: 12.5, weight: FontWeight.w600, color: c.ink)),
        ),
      ]),
    );
  }
}

class _RipplePainter extends CustomPainter {
  const _RipplePainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final maxR = size.shortestSide / 2;
    for (final phase in const [0.0, 0.5]) {
      final k = (progress + phase) % 1.0;
      final r = 32 + (maxR - 32) * Curves.easeOut.transform(k);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * (1 - k) + 0.6
        ..color = color.withValues(alpha: 0.55 * (1 - k));
      canvas.drawCircle(center, r, paint);
    }
    // Un arco che gira lento intorno al disco: l'anello del livello.
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.85);
    canvas.drawArc(Rect.fromCircle(center: center, radius: 38),
        progress * math.pi * 2, math.pi * 1.2, false, arc);
  }

  @override
  bool shouldRepaint(_RipplePainter old) =>
      old.progress != progress || old.color != color;
}
