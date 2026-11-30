import 'package:abilitykids/data/content/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  test('all repo content parses', () {
    final bundle = loadRepoContent();
    expect(bundle.activities, isNotEmpty);
    for (final a in bundle.activities) {
      expect(a.itemCount, greaterThan(0), reason: a.id);
      if (a.stickerId != null) expect(bundle.stickers, contains(a.stickerId), reason: a.id);
      if (a.suggestionId != null) expect(bundle.suggestions, contains(a.suggestionId), reason: a.id);
    }
  });

  test('each format parses into its own type', () {
    final bundle = loadRepoContent();
    final match = bundle.byId('animal_find_01')! as MatchActivity;
    expect(match.environment, Environment.animalVillage);
    expect(match.items.first.correctOption.id, 'elephant');
    expect(match.items.every((i) => i.options.length >= 4), isTrue);

    final seq = bundle.byId('routine_wash_hands')! as SequenceActivity;
    expect(seq.items.first.steps.map((s) => s.id), ['tap_on', 'soap', 'rinse', 'dry']);
    expect(seq.items.first.coreSteps, ['tap_on', 'soap', 'dry']);

    final board = bundle.byId('talk_board_basic')! as ChoiceBoardActivity;
    expect(board.tiles.map((t) => t.id), containsAll(['water', 'help', 'toilet']));
    expect(board.stickerId, isNull, reason: 'the talk board is never rewarded');
  });

  test('unknown activity type is rejected', () {
    expect(
      () => ActivityDef.fromJson({
        'id': 'x',
        'version': 1,
        'type': 'quiz',
        'environment': 'animal_village',
        'skill_area': 'cognitive',
        'title': 'X',
      }),
      throwsFormatException,
    );
  });
}
