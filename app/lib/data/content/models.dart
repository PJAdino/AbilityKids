/// Activity content models, parsed from content/activities/*.json.
/// Mirrors content/schema/activity.schema.json (validated by tools/validate_content.py).
library;

enum ActivityType {
  match('match'),
  sequence('sequence'),
  choiceBoard('choice_board');

  const ActivityType(this.json);
  final String json;

  static ActivityType fromJson(String v) =>
      values.firstWhere((e) => e.json == v, orElse: () => throw FormatException('Unknown activity type: $v'));
}

enum Environment {
  animalVillage('animal_village', 'Animal Village'),
  numberGarden('number_garden', 'Number Garden'),
  dailyLifeTown('daily_life_town', 'Daily Life Town'),
  talkBoard('talk_board', 'Talk Board');

  const Environment(this.json, this.title);
  final String json;
  final String title;

  static Environment fromJson(String v) =>
      values.firstWhere((e) => e.json == v, orElse: () => throw FormatException('Unknown environment: $v'));
}

enum SkillArea {
  communication('communication', 'Communication'),
  cognitive('cognitive', 'Thinking skills'),
  numeracy('numeracy', 'Early numbers'),
  independence('independence', 'Everyday independence');

  const SkillArea(this.json, this.title);
  final String json;
  final String title;

  static SkillArea fromJson(String v) =>
      values.firstWhere((e) => e.json == v, orElse: () => throw FormatException('Unknown skill area: $v'));
}

/// Text plus optional picture and recorded audio.
class MediaRef {
  const MediaRef({required this.text, this.image, this.audio});

  factory MediaRef.fromJson(Map<String, dynamic> j) =>
      MediaRef(text: j['text'] as String, image: j['image'] as String?, audio: j['audio'] as String?);

  final String text;
  final String? image;
  final String? audio;
}

/// A tappable picture card: match option or sequence step.
class PictureCard {
  const PictureCard({required this.id, required this.image, required this.label, this.audio});

  factory PictureCard.fromJson(Map<String, dynamic> j) => PictureCard(
        id: j['id'] as String,
        image: j['image'] as String,
        label: j['label'] as String,
        audio: j['audio'] as String?,
      );

  final String id;
  final String image;
  final String label;
  final String? audio;
}

class MatchItem {
  const MatchItem({
    required this.id,
    required this.prompt,
    required this.correct,
    required this.options,
    required this.hint,
  });

  factory MatchItem.fromJson(Map<String, dynamic> j) => MatchItem(
        id: j['id'] as String,
        prompt: MediaRef.fromJson(j['prompt'] as Map<String, dynamic>),
        correct: j['correct'] as String,
        options: (j['options'] as List).map((o) => PictureCard.fromJson(o as Map<String, dynamic>)).toList(),
        hint: MediaRef.fromJson(j['hint'] as Map<String, dynamic>),
      );

  final String id;
  final MediaRef prompt;
  final String correct;
  final List<PictureCard> options;
  final MediaRef hint;

  PictureCard get correctOption => options.firstWhere((o) => o.id == correct);
}

class SequenceItem {
  const SequenceItem({required this.id, required this.steps, required this.coreSteps});

  factory SequenceItem.fromJson(Map<String, dynamic> j) => SequenceItem(
        id: j['id'] as String,
        steps: (j['steps'] as List).map((s) => PictureCard.fromJson(s as Map<String, dynamic>)).toList(),
        coreSteps: (j['core_steps'] as List).cast<String>(),
      );

  /// In the correct order.
  final List<PictureCard> steps;
  final String id;

  /// Subset (same order) used at lower difficulty.
  final List<String> coreSteps;
}

class BoardTile {
  const BoardTile({required this.id, required this.image, required this.label, required this.phrase, this.audio});

  factory BoardTile.fromJson(Map<String, dynamic> j) => BoardTile(
        id: j['id'] as String,
        image: j['image'] as String,
        label: j['label'] as String,
        phrase: j['phrase'] as String,
        audio: j['audio'] as String?,
      );

  final String id;
  final String image;
  final String label;
  final String phrase;
  final String? audio;
}

sealed class ActivityDef {
  const ActivityDef({
    required this.id,
    required this.version,
    required this.environment,
    required this.skillArea,
    required this.title,
    this.icon,
    this.instruction,
    this.stickerId,
    this.suggestionId,
  });

  factory ActivityDef.fromJson(Map<String, dynamic> j) {
    final type = ActivityType.fromJson(j['type'] as String);
    final id = j['id'] as String;
    final version = j['version'] as int;
    final environment = Environment.fromJson(j['environment'] as String);
    final skillArea = SkillArea.fromJson(j['skill_area'] as String);
    final title = j['title'] as String;
    final icon = j['icon'] as String?;
    final instruction = j['instruction'] == null ? null : MediaRef.fromJson(j['instruction'] as Map<String, dynamic>);
    final stickerId = j['sticker_id'] as String?;
    final suggestionId = j['suggestion_id'] as String?;
    List<Map<String, dynamic>> list(String key) => (j[key] as List).cast<Map<String, dynamic>>();

    return switch (type) {
      ActivityType.match => MatchActivity(
          id: id,
          version: version,
          environment: environment,
          skillArea: skillArea,
          title: title,
          icon: icon,
          instruction: instruction,
          stickerId: stickerId,
          suggestionId: suggestionId,
          items: list('items').map(MatchItem.fromJson).toList(),
        ),
      ActivityType.sequence => SequenceActivity(
          id: id,
          version: version,
          environment: environment,
          skillArea: skillArea,
          title: title,
          icon: icon,
          instruction: instruction,
          stickerId: stickerId,
          suggestionId: suggestionId,
          items: list('items').map(SequenceItem.fromJson).toList(),
        ),
      ActivityType.choiceBoard => ChoiceBoardActivity(
          id: id,
          version: version,
          environment: environment,
          skillArea: skillArea,
          title: title,
          icon: icon,
          tiles: list('tiles').map(BoardTile.fromJson).toList(),
        ),
    };
  }

  final String id;
  final int version;
  final Environment environment;
  final SkillArea skillArea;
  final String title;
  final String? icon;
  final MediaRef? instruction;
  final String? stickerId;
  final String? suggestionId;

  ActivityType get type;
  int get itemCount;
}

class MatchActivity extends ActivityDef {
  const MatchActivity({
    required super.id,
    required super.version,
    required super.environment,
    required super.skillArea,
    required super.title,
    required this.items,
    super.icon,
    super.instruction,
    super.stickerId,
    super.suggestionId,
  });

  final List<MatchItem> items;

  @override
  ActivityType get type => ActivityType.match;
  @override
  int get itemCount => items.length;
}

class SequenceActivity extends ActivityDef {
  const SequenceActivity({
    required super.id,
    required super.version,
    required super.environment,
    required super.skillArea,
    required super.title,
    required this.items,
    super.icon,
    super.instruction,
    super.stickerId,
    super.suggestionId,
  });

  final List<SequenceItem> items;

  @override
  ActivityType get type => ActivityType.sequence;
  @override
  int get itemCount => items.length;
}

/// Not scored and not recorded (design decision D4).
class ChoiceBoardActivity extends ActivityDef {
  const ChoiceBoardActivity({
    required super.id,
    required super.version,
    required super.environment,
    required super.skillArea,
    required super.title,
    required this.tiles,
    super.icon,
  });

  final List<BoardTile> tiles;

  @override
  ActivityType get type => ActivityType.choiceBoard;
  @override
  int get itemCount => tiles.length;
}

class Sticker {
  const Sticker({required this.id, required this.label, required this.image});

  factory Sticker.fromJson(Map<String, dynamic> j) =>
      Sticker(id: j['id'] as String, label: j['label'] as String, image: j['image'] as String);

  final String id;
  final String label;
  final String image;
}
