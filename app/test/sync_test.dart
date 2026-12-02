import 'dart:math';

import 'package:abilitykids/data/auth/session.dart';
import 'package:abilitykids/data/children_repository.dart';
import 'package:abilitykids/data/db/database.dart';
import 'package:abilitykids/data/play_recorder.dart';
import 'package:abilitykids/data/sync/sync_service.dart';
import 'package:abilitykids/features/activity/engine/activity_run.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/features/activity/engine/presentation.dart';
import 'package:abilitykids/features/parent/dashboard_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

/// One phone: its own database, signed in to the shared fake server.
class Phone {
  Phone._(this.db, this.session, this.sync, this.children);

  final AppDatabase db;
  final Session session;
  final SyncService sync;
  final ChildrenRepository children;

  static Future<Phone> create(FakeSyncServer server, FakeAuthApi api, {MemoryTokenStore? store}) async {
    final db = memoryDb();
    store ??= MemoryTokenStore()..values.addAll({'parent_id': 'p1', 'parent_email': 'p@x.com', 'access_token': 'a', 'refresh_token': 'r'});
    final session = Session(api, store);
    await session.load();
    return Phone._(db, session, SyncService(db, server, session), ChildrenRepository(db));
  }

  Future<List<AttemptRow>> attempts() => db.select(db.attempts).get();
  Future<int> dirtyCount() async =>
      (await (db.select(db.attempts)..where((a) => a.dirty)).get()).length +
      (await (db.select(db.children)..where((c) => c.dirty)).get()).length;
}

void main() {
  final bundle = loadRepoContent();
  late FakeSyncServer server;
  late FakeAuthApi api;
  late Phone a, b;

  // Two phones means two databases on purpose.
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() async {
    server = FakeSyncServer();
    api = FakeAuthApi();
    a = await Phone.create(server, api);
    b = await Phone.create(server, api);
  });
  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  Future<void> play(Phone p, String childId) async {
    final run = ActivityRun(
      bundle.byId('animal_find_01')!,
      PresentationConfig.from(const ChildPrefs(), systemReduceMotion: false),
      random: Random(1),
    );
    while (!run.finished) {
      run.tap(run.round.correctId);
      run.advance();
    }
    await PlayRecorder(p.db).record(run, childId: childId);
  }

  test('play offline on phone A, back up, then phone B gets it all', () async {
    final id = await a.children.create(nickname: 'Ami', ageRange: '2-3', avatarId: 'zebra');
    await a.children.savePrefs(id, const ChildPrefs(difficulty: Difficulty.advanced));
    await play(a, id);

    server.offline = true;
    expect(await a.sync.syncNow(), isFalse);
    expect(a.sync.problem, SyncProblem.offline);
    expect(await a.dirtyCount(), greaterThan(0), reason: 'nothing lost while offline');

    server.offline = false;
    expect(await a.sync.syncNow(), isTrue);
    expect(await a.dirtyCount(), 0);
    expect(a.sync.lastSuccess, isNotNull);

    expect(await b.sync.syncNow(), isTrue);
    final kids = await b.children.children();
    expect(kids.single.nickname, 'Ami');
    expect((await b.children.prefs(id)).difficulty, Difficulty.advanced);
    final rows = await b.attempts();
    expect(rows.single.outcome, 'completed');
    expect(Rewards.from(rows, bundle).stickers, {'sticker_elephant'}, reason: 'rewards derive the same on B');
  });

  test('test mode: nothing leaves the phone; after logging in, all of it is backed up', () async {
    final store = MemoryTokenStore();
    final t = await Phone.create(server, api, store: store);
    addTearDown(t.db.close);
    expect(t.session.canPlay, isFalse);
    await t.session.startTestMode();
    expect((t.session.testMode, t.session.signedIn, t.session.canPlay), (true, false, true));

    final id = await t.children.create(nickname: 'Ami', ageRange: '2-3', avatarId: 'zebra');
    await t.children.savePrefs(id, const ChildPrefs(difficulty: Difficulty.advanced));
    await play(t, id);
    expect(await t.sync.syncNow(), isFalse);
    expect(server.calls, 0, reason: 'test mode never talks to the server');

    // Still in test mode after the app restarts.
    final reopened = Session(api, store);
    await reopened.load();
    expect(reopened.testMode, isTrue);

    await t.session.login('p@x.com', 'correct-horse');
    expect((t.session.testMode, t.session.signedIn), (false, true));
    expect(store.values.containsKey('test_mode'), isFalse);
    expect(await t.sync.syncNow(), isTrue);
    expect(await t.dirtyCount(), 0);
    expect(server.children.keys, [id]);
    expect(server.prefs[id]!['difficulty'], 'advanced');
    expect(server.attempts, hasLength(1));

    // Another phone on the same account gets the test-mode play.
    expect(await b.sync.syncNow(), isTrue);
    expect((await b.children.children()).single.nickname, 'Ami');
    expect(await b.attempts(), hasLength(1));
  });

  test('logging out or deleting the account also ends test mode', () async {
    final store = MemoryTokenStore();
    final session = Session(api, store);
    await session.load();
    await session.startTestMode();
    await session.clearLocal();
    expect((session.testMode, session.canPlay), (false, false));
    expect(store.values.containsKey('test_mode'), isFalse);
  });

  test('syncing again sends nothing new and creates no duplicates', () async {
    final id = await a.children.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await play(a, id);
    await a.sync.syncNow();
    await a.sync.syncNow();
    await b.sync.syncNow();
    await b.sync.syncNow();
    expect(server.attempts, hasLength(1));
    expect(await b.attempts(), hasLength(1));
  });

  test('an edit on B reaches A; the newer edit wins', () async {
    final id = await a.children.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await a.sync.syncNow();
    await b.sync.syncNow();
    await Future<void>.delayed(const Duration(milliseconds: 1100)); // timestamps are stored to the second
    await b.children.update(id, nickname: 'Amira', ageRange: '4-5', avatarId: 'parrot');
    await b.sync.syncNow();
    await a.sync.syncNow();
    final child = (await a.children.children()).single;
    expect((child.nickname, child.ageRange, child.avatarId), ('Amira', '4-5', 'parrot'));
  });

  test('deleting a child on A removes it on B', () async {
    final id = await a.children.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await a.sync.syncNow();
    await b.sync.syncNow();
    expect(await b.children.children(), hasLength(1));
    await a.children.delete(id);
    await a.sync.syncNow();
    await b.sync.syncNow();
    expect(await b.children.children(), isEmpty);
  });

  test('expired access token: refreshes and carries on; expired refresh: asks to log in', () async {
    await a.children.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    server.validTokens = {'a2'}; // 'a' has expired
    expect(await a.sync.syncNow(), isTrue);
    expect(api.calls, contains('refresh'));

    server.validTokens = {'a3'};
    api.refreshWorks = false;
    expect(await a.sync.syncNow(), isFalse);
    expect(a.sync.problem, SyncProblem.needsLogin);
    expect(a.session.needsLogin, isTrue);
  });

  test('play of an activity the server does not know yet is kept and sent later', () async {
    final id = await a.children.create(nickname: 'Ami', ageRange: '3-4', avatarId: 'lion');
    await play(a, id);
    server.knownActivities = {'routine_wash_hands'}; // an older server
    expect(await a.sync.syncNow(), isTrue);
    expect(server.attempts, isEmpty);
    expect((await a.attempts()).single.dirty, isTrue, reason: 'kept for later');

    server.knownActivities = null; // server updated
    await a.sync.syncNow();
    expect(server.attempts, hasLength(1));
    expect((await a.attempts()).single.dirty, isFalse);
  });

  group('dashboard numbers (design §7)', () {
    AttemptRow row(String activity, String outcome, String assistance, DateTime at) => AttemptRow(
          id: '$activity-$at',
          childId: 'c',
          activityId: activity,
          activityVersion: 1,
          difficulty: 'standard',
          startedAt: at,
          endedAt: at,
          outcome: outcome,
          assistance: assistance,
          itemsTotal: 3,
          itemsIndependent: 1,
          choicesReduced: false,
          dirty: false,
        );
    final now = DateTime(2026, 12, 1, 12);

    test('plain outcome words, skills by period, support per activity, up to 3 ideas', () {
      final rows = [
        row('animal_find_01', 'completed', 'independent', now.subtract(const Duration(hours: 1))),
        row('animal_find_01', 'completed', 'hint', now.subtract(const Duration(days: 2))),
        row('routine_wash_hands', 'completed', 'demonstration', now.subtract(const Duration(days: 10))),
        row('routine_wash_hands', 'not_completed', 'retry', now.subtract(const Duration(days: 1))),
      ];
      final week = Progress.from(rows, bundle, now: now);
      expect(week.recent.map((r) => r.phrase).toList(), [
        'Completed on their own',
        'Stopped early',
        'Completed with a hint',
        'Completed after a demonstration',
      ]);
      expect(week.playedLast7Days, 3);
      expect(week.stars, 3);
      expect(week.skills.values.reduce((a, b) => a + b), 3, reason: 'the 10-day-old run is outside 7 days');
      final month = Progress.from(rows, bundle, now: now, days: 30);
      expect(month.skills.values.reduce((a, b) => a + b), 4);
      final animals = week.support.firstWhere((s) => s.title == 'Find the animal');
      expect((animals.finished, animals.onTheirOwn), (2, 1));
      expect(week.suggestions, hasLength(2));
    });

    test('friendly dates', () {
      expect(friendlyWhen(DateTime(2026, 12, 1, 9, 5), now), 'Today 09:05');
      expect(friendlyWhen(DateTime(2026, 11, 30, 18, 0), now), 'Yesterday 18:00');
      expect(friendlyWhen(DateTime(2026, 11, 27, 8), now), 'Fri 27 Nov');
    });
  });
}
