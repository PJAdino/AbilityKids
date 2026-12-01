import '../../../data/content/models.dart';
import 'preferences.dart';

/// Everything a renderer needs to know about *how* to present an activity,
/// resolved once from the child's preferences (docs/01 §6.1). Immutable.
class PresentationConfig {
  const PresentationConfig({
    required this.difficulty,
    required this.choicesShown,
    required this.sequenceSteps,
    required this.hintAfterWrong,
    required this.itemsPerActivity,
    required this.instructions,
    required this.feedback,
    required this.soundVolume,
    required this.motion,
    required this.interaction,
    required this.autoAdapt,
    this.choicesFromPrefs,
  });

  factory PresentationConfig.from(ChildPrefs prefs, {required bool systemReduceMotion}) {
    final d = prefs.difficulty;
    final byDifficulty = switch (d) {
      Difficulty.supported => (choices: 2, steps: 2, hintAfter: 1, items: 3),
      Difficulty.standard => (choices: 3, steps: 3, hintAfter: 2, items: 4),
      Difficulty.advanced => (choices: 4, steps: 4, hintAfter: 2, items: 5),
    };
    // The OS "reduce motion" setting is respected on top of the in-app preference.
    final motion = systemReduceMotion && prefs.animations == MotionLevel.normal
        ? MotionLevel.reduced
        : prefs.animations;
    return PresentationConfig(
      difficulty: d,
      choicesShown: prefs.choiceCount ?? byDifficulty.choices,
      sequenceSteps: byDifficulty.steps,
      hintAfterWrong: byDifficulty.hintAfter,
      itemsPerActivity: byDifficulty.items,
      instructions: prefs.instructions,
      feedback: prefs.feedback,
      soundVolume: prefs.soundEffects.volume,
      motion: motion,
      interaction: prefs.interaction,
      autoAdapt: prefs.autoAdapt,
      choicesFromPrefs: prefs.choiceCount,
    );
  }

  final Difficulty difficulty;

  /// Match: options on screen (including the correct one).
  final int choicesShown;

  /// Sequence: steps to order.
  final int sequenceSteps;

  /// Wrong tries on an item before the hint (ladder step 2).
  final int hintAfterWrong;

  /// Match: items per run.
  final int itemsPerActivity;

  final Channel instructions;
  final Channel feedback;
  final double soundVolume;
  final MotionLevel motion;
  final Interaction interaction;
  final bool autoAdapt;

  /// The explicit choice_count preference, if set. The talk board shows all
  /// tiles unless this is set; match uses [choicesShown].
  final int? choicesFromPrefs;

  /// Steps of [item] to use at this difficulty, in the correct order.
  /// Fewer than all steps → the item's core steps (in order), trimmed to fit.
  List<PictureCard> stepsFor(SequenceItem item) {
    if (sequenceSteps >= item.steps.length) return item.steps;
    final core = item.steps.where((s) => item.coreSteps.contains(s.id)).toList();
    final pool = core.length >= sequenceSteps ? core : item.steps;
    return pool.take(sequenceSteps).toList();
  }
}
