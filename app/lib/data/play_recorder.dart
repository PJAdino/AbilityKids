import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../features/activity/engine/activity_run.dart';
import 'db/database.dart';

/// Writes play to the local database (design §6.2: one attempt row per run, on
/// completion or exit; taps are never stored). Rows start `dirty` for sync (M4).
class PlayRecorder {
  PlayRecorder(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  String? _sessionId;

  /// M2 only: a stand-in child until profiles arrive in M3. Fixed id so
  /// restarts reuse it. M3 removes it (and its rows) when real profiles exist.
  static const testChildId = '00000000-0000-4000-8000-00000000c0de';

  Future<void> ensureTestChild() async {
    final now = _clock();
    await _db.into(_db.children).insert(
          ChildrenCompanion.insert(id: testChildId, nickname: 'Test child', ageRange: '3-4', avatarId: 'elephant', updatedAt: now),
          mode: InsertMode.insertOrIgnore,
        );
  }

  /// Saves a finished run. Returns the attempt id.
  Future<String> record(ActivityRun run, {required String childId}) async {
    final r = run.result;
    final now = _clock();
    final attemptId = _uuid.v4();
    await _db.transaction(() async {
      final sessionId = _sessionId ??= _uuid.v4();
      await _db.into(_db.playSessions).insert(
            PlaySessionsCompanion.insert(id: sessionId, childId: childId, startedAt: r.startedAt, endedAt: Value(now)),
            onConflict: DoUpdate((_) => PlaySessionsCompanion(endedAt: Value(now), dirty: const Value(true))),
          );
      await _db.into(_db.attempts).insert(
            AttemptsCompanion.insert(
              id: attemptId,
              childId: childId,
              sessionId: Value(sessionId),
              activityId: run.activity.id,
              activityVersion: run.activity.version,
              difficulty: run.config.difficulty.json,
              startedAt: r.startedAt,
              endedAt: r.endedAt,
              outcome: r.outcome,
              assistance: r.assistance.json,
              itemsTotal: r.itemsTotal,
              itemsIndependent: r.itemsIndependent,
              choicesReduced: Value(r.choicesReduced),
            ),
          );
    });
    return attemptId;
  }

  /// Newest first, for the test menu.
  Stream<List<AttemptRow>> watchRecent({int limit = 6}) => (_db.select(_db.attempts)
        ..orderBy([(a) => OrderingTerm.desc(a.endedAt)])
        ..limit(limit))
      .watch();
}

final playRecorderProvider = Provider<PlayRecorder>((ref) => PlayRecorder(ref.watch(databaseProvider)));

final recentAttemptsProvider = StreamProvider<List<AttemptRow>>((ref) => ref.watch(playRecorderProvider).watchRecent());
