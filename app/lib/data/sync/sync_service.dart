import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/auth_api.dart';
import '../auth/session.dart';
import '../db/database.dart';
import 'sync_api.dart';

/// Why the last sync didn't finish, in words a parent understands.
enum SyncProblem { offline, needsLogin, failed }

/// Backs up play to the server and brings down changes from other devices
/// (docs/01 §8). Never needed for anything a child does: failures are silent
/// in child mode and shown in the grown-ups area.
class SyncService extends ChangeNotifier {
  SyncService(this._db, this._api, this._session, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final SyncApi _api;
  final Session _session;
  final DateTime Function() _clock;

  static const batch = 200;

  /// Rejection reasons that clear up once the server is updated.
  static const retryLater = {'unknown_activity', 'unknown_version'};
  static const maxRounds = 20;

  Timer? _timer;
  bool _running = false;
  SyncProblem? problem;
  DateTime? lastSuccess;

  bool get running => _running;

  Future<void> load() async => lastSuccess = (await _state())?.lastSuccessAt;

  /// Sync soon, coalescing bursts (e.g. after each finished activity).
  void schedule([Duration delay = const Duration(seconds: 30)]) {
    if (!_session.signedIn) return;
    _timer?.cancel();
    _timer = Timer(delay, syncNow);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Pushes everything unsynced and pulls everything new. Returns true on success.
  Future<bool> syncNow() async {
    if (_running || !_session.signedIn) return false;
    _running = true;
    notifyListeners();
    try {
      for (var i = 0; i < maxRounds; i++) {
        if (!await _round()) break;
      }
      problem = null;
      lastSuccess = _clock();
      await _db.into(_db.syncState).insertOnConflictUpdate(
            SyncStateCompanion(id: const Value(1), lastSuccessAt: Value(lastSuccess)),
          );
      return true;
    } on ApiException catch (e) {
      problem = switch (e.code) {
        'network' => SyncProblem.offline,
        'needs_login' => SyncProblem.needsLogin,
        _ => SyncProblem.failed,
      };
      debugPrint('sync stopped: ${e.code}');
      return false;
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  Future<SyncStateRow?> _state() => (_db.select(_db.syncState)..where((s) => s.id.equals(1))).getSingleOrNull();

  static String _ts(DateTime d) => d.toUtc().toIso8601String();
  static DateTime? _dt(Object? v) => v == null ? null : DateTime.parse(v as String);

  /// One push + pull exchange. Returns true if there is more to do.
  Future<bool> _round() async {
    final children = await (_db.select(_db.children)..where((c) => c.dirty)..limit(batch)).get();
    final prefs = await (_db.select(_db.childPreferences)..where((p) => p.dirty)..limit(batch)).get();
    final sessions = await (_db.select(_db.playSessions)..where((s) => s.dirty)..limit(batch)).get();
    final attempts = await (_db.select(_db.attempts)..where((a) => a.dirty)..limit(batch)).get();

    final body = {
      'device_id': _session.deviceId,
      'cursor': (await _state())?.lastCursor,
      'push': {
        'children': [
          for (final c in children)
            {
              'id': c.id,
              'nickname': c.nickname,
              'age_range': c.ageRange,
              'avatar_id': c.avatarId,
              'updated_at': _ts(c.updatedAt),
              'deleted_at': c.deletedAt == null ? null : _ts(c.deletedAt!),
            },
        ],
        'preferences': [
          for (final p in prefs)
            {
              'child_id': p.childId,
              'instructions': p.instructions,
              'sound_effects': p.soundEffects,
              'animations': p.animations,
              'difficulty': p.difficulty,
              'choice_count': p.choiceCount,
              'feedback': p.feedback,
              'interaction': p.interaction,
              'auto_adapt': p.autoAdapt,
              'updated_at': _ts(p.updatedAt),
            },
        ],
        'sessions': [
          for (final s in sessions)
            {
              'id': s.id,
              'child_id': s.childId,
              'started_at': _ts(s.startedAt),
              'ended_at': s.endedAt == null ? null : _ts(s.endedAt!),
            },
        ],
        'attempts': [
          for (final a in attempts)
            {
              'id': a.id,
              'child_id': a.childId,
              'session_id': a.sessionId,
              'activity_id': a.activityId,
              'activity_version': a.activityVersion,
              'difficulty': a.difficulty,
              'started_at': _ts(a.startedAt),
              'ended_at': _ts(a.endedAt),
              'outcome': a.outcome,
              'assistance': a.assistance,
              'items_total': a.itemsTotal,
              'items_independent': a.itemsIndependent,
              'choices_reduced': a.choicesReduced,
            },
        ],
      },
    };

    final res = await _session.authorized((token) => _api.sync(token, body));

    await _db.transaction(() async {
      final accepted = res['accepted'] as Map<String, dynamic>;
      final rejected = (res['rejected'] as List).cast<Map<String, dynamic>>();
      for (final r in rejected) {
        // Reason only, no child content.
        debugPrint('sync rejected ${r['entity']}: ${r['reason']}');
      }
      // Rejected for good → not retried. But "unknown activity/version" means the
      // app has newer content than the server: keep it and retry later.
      Set<String> ids(String key, String entity) => {
            ...(accepted[key] as List).cast<String>(),
            for (final r in rejected)
              if (r['entity'] == entity && !retryLater.contains(r['reason'])) r['id'] as String,
          };

      // Clear "dirty" only if the row hasn't changed again since it was sent.
      final doneChildren = ids('children', 'child');
      for (final c in children.where((c) => doneChildren.contains(c.id))) {
        await (_db.update(_db.children)..where((t) => t.id.equals(c.id) & t.updatedAt.equals(c.updatedAt)))
            .write(const ChildrenCompanion(dirty: Value(false)));
      }
      final donePrefs = ids('preferences', 'preferences');
      for (final p in prefs.where((p) => donePrefs.contains(p.childId))) {
        await (_db.update(_db.childPreferences)
              ..where((t) => t.childId.equals(p.childId) & t.updatedAt.equals(p.updatedAt)))
            .write(const ChildPreferencesCompanion(dirty: Value(false)));
      }
      final doneSessions = ids('sessions', 'session');
      for (final s in sessions.where((s) => doneSessions.contains(s.id))) {
        await (_db.update(_db.playSessions)
              ..where((t) => t.id.equals(s.id) & (s.endedAt == null ? t.endedAt.isNull() : t.endedAt.equals(s.endedAt!))))
            .write(const PlaySessionsCompanion(dirty: Value(false)));
      }
      final doneAttempts = ids('attempts', 'attempt');
      if (doneAttempts.isNotEmpty) {
        await (_db.update(_db.attempts)..where((t) => t.id.isIn(doneAttempts)))
            .write(const AttemptsCompanion(dirty: Value(false)));
      }

      await _applyPull(res['pull'] as Map<String, dynamic>);
      await _db.into(_db.syncState).insertOnConflictUpdate(
            SyncStateCompanion(id: const Value(1), lastCursor: Value(res['cursor'] as int)),
          );
    });

    final fullBatch = [children, prefs, sessions, attempts].any((l) => l.length == batch);
    return res['has_more'] == true || fullBatch;
  }

  /// Changes from other devices. Children and preferences: last write wins
  /// (a local edit not yet sent and newer than the server's is kept).
  /// Attempts: insert-or-ignore.
  Future<void> _applyPull(Map<String, dynamic> pull) async {
    for (final c in (pull['children'] as List).cast<Map<String, dynamic>>()) {
      final id = c['id'] as String;
      final remoteAt = _dt(c['updated_at'])!;
      final local = await (_db.select(_db.children)..where((t) => t.id.equals(id))).getSingleOrNull();
      final deleted = _dt(c['deleted_at']);
      if (local != null && !remoteAt.isAfter(local.updatedAt) && !(deleted != null && local.deletedAt == null)) {
        continue;
      }
      await _db.into(_db.children).insertOnConflictUpdate(ChildrenCompanion.insert(
            id: id,
            nickname: c['nickname'] as String,
            ageRange: c['age_range'] as String,
            avatarId: c['avatar_id'] as String,
            updatedAt: remoteAt,
            deletedAt: Value(local?.deletedAt ?? deleted),
            dirty: const Value(false),
          ));
    }
    for (final p in (pull['preferences'] as List).cast<Map<String, dynamic>>()) {
      final childId = p['child_id'] as String;
      final remoteAt = _dt(p['updated_at'])!;
      final local =
          await (_db.select(_db.childPreferences)..where((t) => t.childId.equals(childId))).getSingleOrNull();
      if (local != null && !remoteAt.isAfter(local.updatedAt)) continue;
      await _db.into(_db.childPreferences).insertOnConflictUpdate(ChildPreferencesCompanion.insert(
            childId: childId,
            instructions: p['instructions'] as String,
            soundEffects: p['sound_effects'] as String,
            animations: p['animations'] as String,
            difficulty: p['difficulty'] as String,
            choiceCount: Value(p['choice_count'] as int?),
            feedback: p['feedback'] as String,
            interaction: p['interaction'] as String,
            autoAdapt: p['auto_adapt'] as bool,
            updatedAt: remoteAt,
            dirty: const Value(false),
          ));
    }
    for (final a in (pull['attempts'] as List).cast<Map<String, dynamic>>()) {
      await _db.into(_db.attempts).insert(
            AttemptsCompanion.insert(
              id: a['id'] as String,
              childId: a['child_id'] as String,
              sessionId: Value(a['session_id'] as String?),
              activityId: a['activity_id'] as String,
              activityVersion: a['activity_version'] as int,
              difficulty: a['difficulty'] as String,
              startedAt: _dt(a['started_at'])!,
              endedAt: _dt(a['ended_at'])!,
              outcome: a['outcome'] as String,
              assistance: a['assistance'] as String,
              itemsTotal: a['items_total'] as int,
              itemsIndependent: a['items_independent'] as int,
              choicesReduced: Value(a['choices_reduced'] as bool),
              dirty: const Value(false),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }
}

final syncServiceProvider = Provider<SyncService>((ref) {
  final s = SyncService(ref.watch(databaseProvider), ref.watch(syncApiProvider), ref.watch(sessionProvider));
  ref.onDispose(s.dispose);
  return s;
});
