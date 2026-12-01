/// The adaptation ladder (docs/01 §6.3): deterministic help per item, based only
/// on how many wrong tries the child has made on that item.
library;

/// What happened on an item, lowest to highest. Names match the API.
enum Assistance {
  none('none'),
  independent('independent'),
  retry('retry'),
  hint('hint'),
  demonstration('demonstration');

  const Assistance(this.json);
  final String json;

  Assistance max(Assistance other) => other.index > index ? other : this;
}

enum HelpStep {
  /// Gentle "let's try again"; the wrong option shakes and dims.
  retry,

  /// The correct option pulses and the hint is spoken.
  hint,

  /// One distractor is removed (never below 2 options), plus the hint.
  fewerChoices,

  /// An animated hand shows the answer; the child then taps it.
  demonstrate,
}

class HelpLadder {
  const HelpLadder({required this.hintAfterWrong, required this.autoAdapt});

  /// 1 on *supported*, else 2.
  final int hintAfterWrong;

  /// Off → only retry and hint, repeating.
  final bool autoAdapt;

  /// Help to give after the [wrongTries]-th wrong try on an item (1-based).
  HelpStep afterWrong(int wrongTries) {
    assert(wrongTries >= 1);
    if (wrongTries < hintAfterWrong) return HelpStep.retry;
    if (!autoAdapt || wrongTries < 3) return HelpStep.hint;
    if (wrongTries == 3) return HelpStep.fewerChoices;
    return HelpStep.demonstrate;
  }

  static Assistance assistanceFor(HelpStep step) => switch (step) {
        HelpStep.retry => Assistance.retry,
        HelpStep.hint || HelpStep.fewerChoices => Assistance.hint,
        HelpStep.demonstrate => Assistance.demonstration,
      };
}
