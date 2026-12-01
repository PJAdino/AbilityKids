import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../features/activity/engine/activity_run.dart';
import 'db/database.dart';
import 'sync/sync_service.dart';

/// Writes play to the local database (design §6.2: one attempt row per run, on
/// completion or exit; taps are never stored). Rows start `dirty` for sync (M4).
class PlayRecorder {
  PlayRecorder(this._db, {DateTime Function()? clock, this.onRecorded}) : _clock = clock ?? DateTime.now;

  /// Called after each saved run (schedules a backup).
  final void Function()? onRecorded;

  final AppDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  String? _sessionId;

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
    onRecorded?.call();
    return attemptId;
  }

}

final playRecorderProvider = Provider<PlayRecorder>(
  (ref) => PlayRecorder(ref.watch(databaseProvider), onRecorded: () => ref.read(syncServiceProvider).schedule()),
);

