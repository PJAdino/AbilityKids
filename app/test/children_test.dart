import 'package:abilitykids/data/children_repository.dart';
import 'package:abilitykids/data/db/database.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/features/child/play_time.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  final bundle = loadRepoContent();
  late AppDatabase db;
  late ChildrenRepository repo;

  setUp(() {
    db = memoryDb();
    repo = ChildrenRepository(db);
  });
  tearDown(() => db.close());

  test('create stores the child with age-based default preferences, dirty for sync', () async {
    final young = await repo.create(nickname: ' Ami ', ageRange: '2-3', avatarId: 'zebra');
    final older = await repo.create(nickname: 'Bo', ageRange: '4-5', avatarId: 'lion');
    expect((await repo.prefs(young)).difficulty, Difficulty.supported);
    expect((await repo.prefs(older)).difficulty, Difficulty.standard);
    final rows = await repo.children();
    expect(rows.map((r) => r.nickname), containsAll(['Ami', 'Bo']), reason: 'nickname trimmed');
    expect(rows.every((r) => r.dirty), isTrue);
  });

  test('preferences round-trip, including clearing the choice count', () async {
    final id = await repo.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    const p = ChildPrefs(
      instructions: Channel.visual,
      soundEffects: SoundLevel.reduced,
      animations: MotionLevel.off,
      difficulty: Difficulty.advanced,
      choiceCount: 2,
      feedback: Channel.audio,
      interaction: Interaction.drag,
      autoAdapt: false,
    );
    await repo.savePrefs(id, p);
    final back = await repo.prefs(id);
    expect(
      (back.instructions, back.soundEffects, back.animations, back.difficulty, back.choiceCount, back.feedback, back.interaction, back.autoAdapt),
      (Channel.visual, SoundLevel.reduced, MotionLevel.off, Difficulty.advanced, 2, Channel.audio, Interaction.drag, false),
    );
    await repo.savePrefs(id, back.copyWith(choiceCount: () => null));
    expect((await repo.prefs(id)).choiceCount, isNull);
  });

  test('delete hides the child at once (soft delete for sync)', () async {
    final id = await repo.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await repo.delete(id);
    expect(await repo.children(), isEmpty);
    final row = await (db.select(db.children)..where((c) => c.id.equals(id))).getSingle();
    expect((row.deletedAt != null, row.dirty), (true, true));
  });

  test('wipeLocal and the legacy test child cleanup', () async {
    await db.into(db.children).insert(ChildrenCompanion.insert(
          id: '00000000-0000-4000-8000-00000000c0de',
          nickname: 'Test child',
          ageRange: '3-4',
          avatarId: 'elephant',
          updatedAt: DateTime(2026),
        ));
    await repo.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await repo.removeLegacyTestChild();
    expect((await repo.children()).map((c) => c.nickname), ['Ami']);
    await repo.wipeLocal();
    expect(await repo.children(), isEmpty);
  });

  group('rewards (design §7): derived from attempts', () {
    AttemptRow attempt(String activity, String outcome) => AttemptRow(
          id: '$activity-$outcome-${DateTime.now().microsecondsSinceEpoch}',
          childId: 'c',
          activityId: activity,
          activityVersion: 1,
          difficulty: 'standard',
          startedAt: DateTime(2026),
          endedAt: DateTime(2026),
          outcome: outcome,
          assistance: 'hint',
          itemsTotal: 3,
          itemsIndependent: 1,
          choicesReduced: false,
          dirty: true,
        );

    test('a star per completed attempt at any help level; a sticker on first completion', () {
      final r = Rewards.from([
        attempt('animal_find_01', 'completed'),
        attempt('animal_find_01', 'completed'),
        attempt('routine_wash_hands', 'not_completed'),
        attempt('talk_board_basic', 'completed'),
      ], bundle);
      expect(r.stars, 3);
      expect(r.stickers, {'sticker_elephant'}, reason: 'talk board has no sticker; unfinished runs earn none');
      expect(r.completedActivities, {'animal_find_01', 'talk_board_basic'});
    });

    test('nothing completed → no stars or stickers', () {
      final r = Rewards.from([attempt('animal_find_01', 'not_completed')], bundle);
      expect(r.stars, 0);
      expect(r.stickers, isEmpty);
    });
  });

  test('play time: break after 5 activities or 15 minutes', () {
    final start = DateTime(2026, 12, 1, 9);
    expect(PlayTime(startedAt: start, activities: 4).shouldStop(start.add(const Duration(minutes: 14))), isFalse);
    expect(PlayTime(startedAt: start, activities: 5).shouldStop(start), isTrue);
    expect(PlayTime(startedAt: start).shouldStop(start.add(const Duration(minutes: 15))), isTrue);
  });

}
