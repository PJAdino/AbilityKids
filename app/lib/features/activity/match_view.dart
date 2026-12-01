import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/picture_tile.dart';
import 'engine/activity_run.dart';
import 'engine/ladder.dart';

/// Match: the prompt picture on top, 2–4 answer cards below (docs/01 §6.4).
class MatchView extends StatelessWidget {
  const MatchView({super.key, required this.run, required this.shakes, required this.onTap, required this.onPromptTap});

  final ActivityRun run;
  final Map<String, int> shakes;
  final ValueChanged<String> onTap;
  final VoidCallback onPromptTap;

  @override
  Widget build(BuildContext context) {
    final round = run.round;
    final celebrating = run.phase != RunPhase.playing;
    return LayoutBuilder(
      builder: (context, box) {
        final visible = round.visible;
        const gap = AkSizes.targetGap;
        // Three in a row only if each card can still be big (≥140 dp); otherwise two large columns.
        final threeFit = (box.maxWidth - gap * 2) / 3 >= 140;
        final cols = visible.length <= 2 ? visible.length : (visible.length == 3 && threeFit ? 3 : 2);
        final rows = (visible.length / cols).ceil();
        final promptSize = min(box.maxHeight * (rows > 1 ? 0.26 : 0.32), 200.0);
        final byWidth = (box.maxWidth - gap * (cols - 1)) / cols;
        final byHeight = (box.maxHeight - promptSize - gap * (rows + 1) - 40) / rows;
        final tile = min(min(byWidth, byHeight), 210.0).clamp(AkSizes.childTarget, 210.0);
        return Column(
          children: [
            // Keyed by round so each new item pops in fresh.
            PopIn(key: ValueKey('prompt-${run.roundIndex}'), child: _PromptCard(round: round, size: promptSize, onTap: onPromptTap)),
            const Spacer(),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final (i, o) in visible.indexed)
                  PopIn(
                    key: ValueKey('opt-${run.roundIndex}-${o.id}'),
                    delay: Duration(milliseconds: 80 * i),
                    child: Shake(
                      trigger: shakes[o.id] ?? 0,
                      child: Pulse(
                        active: (round.hinting && o.id == round.correctId) || (celebrating && o.id == round.correctId),
                        color: celebrating ? AkColors.leaf : AkColors.sunshine,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            PictureTile(
                              key: ValueKey('option-${o.id}'),
                              id: o.id,
                              image: o.image,
                              label: o.label,
                              size: tile,
                              accent: AkColors.accentFor(o.id),
                              dimmed: round.lastWrongId == o.id && round.help == HelpStep.retry && !celebrating,
                              onTap: () => onTap(o.id),
                            ),
                            if (round.demonstrating && o.id == round.correctId && !celebrating)
                              Positioned.fill(child: DemoHand(size: tile * 0.45)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const Spacer(),
          ],
        );
      },
    );
  }
}

/// "Find this one". Round 1 shows the picture (match identical pictures); later
/// rounds show only the word, or only a big "listen" button, so the child has to
/// know the animal. When help arrives (hint), the picture comes back.
class _PromptCard extends StatelessWidget {
  const _PromptCard({required this.round, required this.size, required this.onTap});

  final Round round;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = round.prompt!;
    final text = Theme.of(context).textTheme;
    final mode = round.hinting ? PromptMode.picture : round.promptMode;
    final Widget body = switch (mode) {
      PromptMode.picture => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (p.image != null) AkImage(p.image!, label: p.text, size: size * 0.72),
            Text(p.text, style: text.headlineMedium),
          ],
        ),
      PromptMode.word => Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(p.text, style: text.displayMedium))),
              const SizedBox(width: 12),
              Image.asset('assets/ui/speaker.png', width: 48, height: 48),
            ],
          ),
        ),
      PromptMode.voice => Padding(
          padding: const EdgeInsets.all(10),
          child: Semantics(
            label: 'Listen: ${p.text}',
            child: Image.asset('assets/ui/speaker.png', width: size * 0.55, height: size * 0.55),
          ),
        ),
    };
    return GestureDetector(
      key: ValueKey('prompt-card-${mode.name}'),
      onTap: onTap,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: Container(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 8),
          decoration: BoxDecoration(
            color: AkColors.sunshine.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(36),
            border: Border.all(color: AkColors.sunshine, width: 4),
          ),
          child: body,
        ),
      ),
    );
  }
}