/// A child's presentation preferences (docs/01 §6.1). Same values as the API and
/// the local `child_preferences` table; changing them never touches progress data.
library;

enum Channel {
  audio('audio'),
  visual('visual'),
  both('both');

  const Channel(this.json);
  final String json;

  bool get hasAudio => this != visual;
  bool get hasVisual => this != audio;

  static Channel fromJson(String v) => values.firstWhere((e) => e.json == v);
}

enum SoundLevel {
  normal('normal'),
  reduced('reduced'),
  muted('muted');

  const SoundLevel(this.json);
  final String json;

  double get volume => switch (this) { normal => 1.0, reduced => 0.4, muted => 0.0 };

  static SoundLevel fromJson(String v) => values.firstWhere((e) => e.json == v);
}

enum MotionLevel {
  normal('normal'),
  reduced('reduced'),
  off('off');

  const MotionLevel(this.json);
  final String json;

  static MotionLevel fromJson(String v) => values.firstWhere((e) => e.json == v);
}

enum Difficulty {
  supported('supported'),
  standard('standard'),
  advanced('advanced');

  const Difficulty(this.json);
  final String json;

  static Difficulty fromJson(String v) => values.firstWhere((e) => e.json == v);

  /// Default for an age range (design §6.1): supported for 2–3, else standard.
  static Difficulty forAge(String ageRange) => ageRange == '2-3' ? supported : standard;
}

enum Interaction {
  tap('tap'),
  drag('drag');

  const Interaction(this.json);
  final String json;

  static Interaction fromJson(String v) => values.firstWhere((e) => e.json == v);
}

class ChildPrefs {
  const ChildPrefs({
    this.instructions = Channel.both,
    this.soundEffects = SoundLevel.normal,
    this.animations = MotionLevel.normal,
    this.difficulty = Difficulty.standard,
    this.choiceCount,
    this.feedback = Channel.both,
    this.interaction = Interaction.tap,
    this.autoAdapt = true,
  }) : assert(choiceCount == null || (choiceCount >= 2 && choiceCount <= 4));

  factory ChildPrefs.defaultsForAge(String ageRange) => ChildPrefs(difficulty: Difficulty.forAge(ageRange));

  final Channel instructions;
  final SoundLevel soundEffects;
  final MotionLevel animations;
  final Difficulty difficulty;

  /// null = use the difficulty's default.
  final int? choiceCount;
  final Channel feedback;
  final Interaction interaction;
  final bool autoAdapt;

  ChildPrefs copyWith({
    Channel? instructions,
    SoundLevel? soundEffects,
    MotionLevel? animations,
    Difficulty? difficulty,
    int? Function()? choiceCount,
    Channel? feedback,
    Interaction? interaction,
    bool? autoAdapt,
  }) =>
      ChildPrefs(
        instructions: instructions ?? this.instructions,
        soundEffects: soundEffects ?? this.soundEffects,
        animations: animations ?? this.animations,
        difficulty: difficulty ?? this.difficulty,
        choiceCount: choiceCount != null ? choiceCount() : this.choiceCount,
        feedback: feedback ?? this.feedback,
        interaction: interaction ?? this.interaction,
        autoAdapt: autoAdapt ?? this.autoAdapt,
      );
}
