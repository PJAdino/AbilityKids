import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/content/models.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/motion.dart';
import '../../shared/picture_tile.dart';
import 'engine/activity_run.dart';
import 'engine/ladder.dart';
import 'engine/preferences.dart';
import 'engine/presentation.dart';

/// Sequence: numbered slots on top, shuffled step cards below (docs/01 §6.4).
/// First the routine is shown in the slots, in order ("watch me first"); then
/// the child taps each card into the next slot (or drags, with `interaction = drag`).
class SequenceView extends StatelessWidget {
  const SequenceView({
    super.key,
    required this.run,
    required this.shakes,
    required this.onTap,
    required this.config,
    this.demoStep,
  });

  final ActivityRun run;
  final Map<String, int> shakes;
  final ValueChanged<String> onTap;
  final PresentationConfig config;

  /// While the routine is being shown: the step currently shown (-1 = none yet).
  final int? demoStep;

  @override
  Widget build(BuildContext context) {
    final steps = run.sequenceSteps;
    final round = run.round;
    final celebrating = run.phase != RunPhase.playing;
    final nextSlot = run.placed.length;
    final drag = config.interaction == Interaction.drag;
    final watching = demoStep != null;
    // Easiest level: empty slots show a faint outline of the picture that goes there.
    final ghosts = config.difficulty == Difficulty.supported;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 16.0;
        final n = steps.length;
        final slot = min((box.maxWidth - gap * (n - 1)) / n, min(box.maxHeight * 0.3, 170.0));
        final remaining = run.sequenceCards.where((c) => !run.placed.contains(c.id)).toList();
        final cardCols = min(remaining.length, box.maxWidth > 600 ? 4 : 2).clamp(1, 4);
        final card = min((box.maxWidth - AkSizes.targetGap * (cardCols - 1)) / cardCols, 190.0).clamp(AkSizes.childTarget, 190.0);
        return Column(
          children: [
            // Slots: 1, 2, 3… filled ones show the placed step.
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < n; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  _Slot(
                    key: ValueKey('slot-$i'),
                    index: i,
                    size: slot,
                    filled: watching ? (i <= demoStep! ? steps[i] : null) : (i < run.placed.length ? steps[i] : null),
                    ghost: ghosts && !watching ? steps[i] : null,
                    glowing: watching ? i == demoStep : (i == nextSlot && !celebrating && round.hinting),
                    acceptDrops: drag && i == nextSlot && !celebrating,
                    onDrop: onTap,
                  ),
                ],
              ],
            ),
            const Spacer(),
            // While watching, the cards wait faded below and can't be tapped.
            IgnorePointer(
              ignoring: watching,
              child: AnimatedOpacity(
                duration: MotionScope.duration(context, const Duration(milliseconds: 300)),
                opacity: watching ? 0.3 : 1,
                child: Wrap(
              alignment: WrapAlignment.center,
              spacing: AkSizes.targetGap,
              runSpacing: AkSizes.targetGap,
              children: [
                for (final c in remaining)
                  _card(
                    c.id,
                    Shake(
                      trigger: shakes[c.id] ?? 0,
                      child: Pulse(
                        active: !celebrating && round.hinting && c.id == round.correctId,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            PictureTile(
                              key: ValueKey('step-${c.id}'),
                              id: c.id,
                              image: c.image,
                              label: c.label,
                              size: card,
                              accent: AkColors.accentFor(c.id),
                              // Fewer choices: other cards fade for this slot only.
                              dimmed: !celebrating &&
                                  (round.removed.contains(c.id) ||
                                      (round.lastWrongId == c.id && round.help == HelpStep.retry)),
                              onTap: drag ? null : () => onTap(c.id),
                            ),
                            if (round.demonstrating && c.id == round.correctId && !celebrating)
                              Positioned.fill(child: DemoHand(size: card * 0.45)),
                          ],
                        ),
                      ),
                    ),
                    drag: drag,
                    size: card,
                  ),
              ],
                ),
              ),
            ),
            const Spacer(),
          ],
        );
      },
    );
  }

  Widget _card(String id, Widget child, {required bool drag, required double size}) {
    if (!drag) return child;
    return Draggable<String>(
      data: id,
      feedback: Material(color: Colors.transparent, child: Opacity(opacity: 0.9, child: SizedBox(width: size, child: child))),
      childWhenDragging: Opacity(opacity: 0.25, child: child),
      child: child,
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    super.key,
    required this.index,
    required this.size,
    required this.filled,
    required this.glowing,
    this.ghost,
    required this.acceptDrops,
    required this.onDrop,
  });

  final int index;
  final double size;
  final PictureCard? filled;
  final bool glowing;
  final PictureCard? ghost;
  final bool acceptDrops;
  final ValueChanged<String> onDrop;

  @override
  Widget build(BuildContext context) {
    Widget slot(bool hovering) => Pulse(
          active: glowing || hovering,
          child: AnimatedContainer(
            duration: MotionScope.duration(context, const Duration(milliseconds: 200)),
            width: size,
            height: size * 1.12,
            decoration: BoxDecoration(
              color: filled == null ? AkColors.card.withValues(alpha: hovering ? 0.95 : 0.6) : Colors.transparent,
              borderRadius: BorderRadius.circular(AkSizes.radius),
              border: filled == null ? Border.all(color: AkColors.inkSoft.withValues(alpha: 0.35), width: 3) : null,
            ),
            alignment: Alignment.center,
            child: filled == null
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      if (ghost != null)
                        Opacity(opacity: 0.22, child: AkImage(ghost!.image, label: ghost!.label, size: size * 0.62)),
                      Align(
                        alignment: ghost != null ? const Alignment(-0.75, -0.8) : Alignment.center,
                        child: Text('${index + 1}',
                            style: (ghost != null
                                    ? Theme.of(context).textTheme.titleLarge!
                                    : Theme.of(context).textTheme.displaySmall!)
                                .copyWith(color: AkColors.inkSoft.withValues(alpha: 0.45))),
                      ),
                    ],
                  )
                : PopIn(
                    child: PictureTile(
                      id: filled!.id,
                      image: filled!.image,
                      label: filled!.label,
                      size: size,
                      accent: AkColors.leaf,
                      showLabel: false,
                      tilt: false,
                    ),
                  ),
          ),
        );
    if (!acceptDrops) return slot(false);
    return DragTarget<String>(
      onAcceptWithDetails: (d) => onDrop(d.data),
      builder: (context, candidate, _) => slot(candidate.isNotEmpty),
    );
  }
}
