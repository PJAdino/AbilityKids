import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../features/activity/engine/preferences.dart';
import 'content/content_repository.dart';
import 'db/database.dart';
import 'sync/sync_service.dart';

/// Avatars a child can pick (same list as the API).
const avatars = ['lion', 'elephant', 'giraffe', 'zebra', 'monkey', 'hippo', 'turtle', 'parrot'];
const ageRanges = ['2-3', '3-4', '4-5'];

String avatarAsset(String id) => 'assets/avatars/$id.png';

/// Child profiles and their preferences, on the device (offline OK, design §3.1).
/// Every change is marked dirty; Day 4 sync pushes it to the server.
class ChildrenRepository {
  ChildrenRepository(this._db, {DateTime Function()? clock, this.onChanged}) : _clock = clock ?? DateTime.now;

  /// Called after a parent edits a profile or settings (schedules a backup).
  final void Function()? onChanged;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Stream<List<ChildRow>> watchChildren() => (_db.select(_db.children)
        ..where((c) => c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.nickname)]))
      .watch();

  Future<List<ChildRow>> children() => (_db.select(_db.children)..where((c) => c.deletedAt.isNull())).get();

  Stream<ChildRow?> watchChild(String id) =>
      (_db.select(_db.children)..where((c) => c.id.equals(id) & c.deletedAt.isNull())).watchSingleOrNull();

  /// Creates the child with the age-based default preferences (design §6.1).
  Future<String> create({required String nickname, required String ageRange, required String avatarId}) async {
    final id = const Uuid().v4();
    final now = _clock();
    await _db.transaction(() async {
      await _db.into(_db.children).insert(ChildrenCompanion.insert(
            id: id,
            nickname: nickname.trim(),
            ageRange: ageRange,
            avatarId: avatarId,
            updatedAt: now,
          ));
      await _writePrefs(id, ChildPrefs.defaultsForAge(ageRange), now);
    });
    onChanged?.call();
    return id;
  }

  Future<void> update(String id, {required String nickname, required String ageRange, required String avatarId}) async {
    await (_db.update(_db.children)..where((c) => c.id.equals(id))).write(ChildrenCompanion(
      nickname: Value(nickname.trim()),
      ageRange: Value(ageRange),
      avatarId: Value(avatarId),
      updatedAt: Value(_clock()),
      dirty: const Value(true),
    ));
    onChanged?.call();
  }

  /// Soft delete: hidden at once, removed from the server on sync, purged there after 30 days.
  Future<void> delete(String id) async {
    await (_db.update(_db.children)..where((c) => c.id.equals(id))).write(ChildrenCompanion(
      deletedAt: Value(_clock()),
      updatedAt: Value(_clock()),
      dirty: const Value(true),
    ));
    onChanged?.call();
  }

  Stream<ChildPrefs> watchPrefs(String childId) =>
      (_db.select(_db.childPreferences)..where((p) => p.childId.equals(childId))).watchSingleOrNull().map(
            (row) => row == null ? const ChildPrefs() : prefsFromRow(row),
          );

  Future<ChildPrefs> prefs(String childId) async {
    final row = await (_db.select(_db.childPreferences)..where((p) => p.childId.equals(childId))).getSingleOrNull();
    return row == null ? const ChildPrefs() : prefsFromRow(row);
  }

  Future<void> savePrefs(String childId, ChildPrefs p) async {
    await _writePrefs(childId, p, _clock());
    onChanged?.call();
  }

  Future<void> _writePrefs(String childId, ChildPrefs p, DateTime now) =>
      _db.into(_db.childPreferences).insertOnConflictUpdate(ChildPreferencesCompanion.insert(
            childId: childId,
            instructions: p.instructions.json,
            soundEffects: p.soundEffects.json,
            animations: p.animations.json,
            difficulty: p.difficulty.json,
            choiceCount: Value(p.choiceCount),
            feedback: p.feedback.json,
            interaction: p.interaction.json,
            autoAdapt: p.autoAdapt,
            updatedAt: now,
            dirty: const Value(true),
          ));

  static ChildPrefs prefsFromRow(PreferencesRow r) => ChildPrefs(
        instructions: Channel.fromJson(r.instructions),
        soundEffects: SoundLevel.fromJson(r.soundEffects),
        animations: MotionLevel.fromJson(r.animations),
        difficulty: Difficulty.fromJson(r.difficulty),
        choiceCount: r.choiceCount,
        feedback: Channel.fromJson(r.feedback),
        interaction: Interaction.fromJson(r.interaction),
        autoAdapt: r.autoAdapt,
      );

  /// Removes the M2 stand-in "Test child" (and, by cascade, its play records).
  Future<void> removeLegacyTestChild() =>
      (_db.delete(_db.children)..where((c) => c.id.equals('00000000-0000-4000-8000-00000000c0de'))).go();

  /// Removes everything on this device (logging out with "remove data").
  Future<void> wipeLocal() => _db.transaction(() async {
        await _db.delete(_db.attempts).go();
        await _db.delete(_db.playSessions).go();
        await _db.delete(_db.childPreferences).go();
        await _db.delete(_db.children).go();
        await _db.delete(_db.syncState).go();
      });
}

/// Stars and stickers, derived from attempts (design §7, decision D2):
/// a star per completed attempt; an activity's sticker on its first completion.
class Rewards {
  const Rewards({required this.stars, required this.stickers, required this.completedActivities});

  final int stars;
  final Set<String> stickers;
  final Set<String> completedActivities;

  static Rewards from(List<AttemptRow> attempts, ContentBundle content) {
    final completed = attempts.where((a) => a.outcome == 'completed').toList();
    final done = {for (final a in completed) a.activityId};
    return Rewards(
      stars: completed.length,
      completedActivities: done,
      stickers: {
        for (final id in done) ?content.byId(id)?.stickerId,
      },
    );
  }
}

class RewardsRepository {
  RewardsRepository(this._db);

  final AppDatabase _db;

  Stream<List<AttemptRow>> watchAttempts(String childId) =>
      (_db.select(_db.attempts)..where((a) => a.childId.equals(childId))).watch();

  Future<bool> hasCompleted(String childId, String activityId) async {
    final row = await (_db.select(_db.attempts)
          ..where((a) => a.childId.equals(childId) & a.activityId.equals(activityId) & a.outcome.equals('completed'))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }
}

final childrenRepositoryProvider = Provider<ChildrenRepository>(
  (ref) => ChildrenRepository(
    ref.watch(databaseProvider),
    onChanged: () => ref.read(syncServiceProvider).schedule(const Duration(seconds: 5)),
  ),
);
final rewardsRepositoryProvider = Provider<RewardsRepository>((ref) => RewardsRepository(ref.watch(databaseProvider)));

final childrenProvider = StreamProvider<List<ChildRow>>((ref) => ref.watch(childrenRepositoryProvider).watchChildren());

final childProvider = StreamProvider.family<ChildRow?, String>(
  (ref, id) => ref.watch(childrenRepositoryProvider).watchChild(id),
);

final prefsProvider = StreamProvider.family<ChildPrefs, String>(
  (ref, id) => ref.watch(childrenRepositoryProvider).watchPrefs(id),
);

/// All of a child's play records (for the parent dashboard).
final attemptsProvider = StreamProvider.family<List<AttemptRow>, String>(
  (ref, childId) => ref.watch(rewardsRepositoryProvider).watchAttempts(childId),
);

final rewardsProvider = StreamProvider.family<Rewards, String>((ref, childId) async* {
  final content = await ref.watch(contentProvider.future);
  yield* ref.watch(rewardsRepositoryProvider).watchAttempts(childId).map((a) => Rewards.from(a, content));
});
