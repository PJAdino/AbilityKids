import 'dart:io';

import 'package:abilitykids/core/audio.dart';
import 'package:abilitykids/data/api/auth_api.dart';
import 'package:abilitykids/data/auth/session.dart';
import 'package:abilitykids/data/children_repository.dart';
import 'package:abilitykids/data/content/content_repository.dart';
import 'package:abilitykids/data/content/models.dart';
import 'package:abilitykids/data/db/database.dart';
import 'package:abilitykids/data/sync/sync_api.dart';
import 'package:abilitykids/data/sync/sync_service.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/main.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real content/ folder from the repo (tests run with cwd = app/).
ContentBundle loadRepoContent() {
  final root = Directory('../content');
  final activityFiles = Directory('${root.path}/activities')
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'));
  return ContentBundle.parse(
    activityJsons: activityFiles.map((f) => f.readAsStringSync()),
    rewardsJson: File('${root.path}/rewards.json').readAsStringSync(),
    suggestionsJson: File('${root.path}/suggestions.json').readAsStringSync(),
    voiceJson: File('${root.path}/voice.json').readAsStringSync(),
  );
}

AppDatabase memoryDb() => AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));

/// A pretend server: code 123456 verifies, password "correct-horse" logs in.
class FakeAuthApi implements AuthApi {
  final calls = <String>[];
  bool offline = false;

  void _check() {
    if (offline) throw const ApiException('network');
  }

  @override
  Future<void> register({required String email, required String password}) async {
    _check();
    calls.add('register $email');
    if (email.startsWith('taken')) throw const ApiException('email_taken');
  }

  @override
  Future<void> verifyEmail({required String email, required String code}) async {
    _check();
    calls.add('verify $email');
    if (code != '123456') throw const ApiException('invalid_code');
  }

  @override
  Future<void> resendCode({required String email}) async => calls.add('resend $email');

  @override
  Future<Tokens> login({required String email, required String password, required String deviceId}) async {
    _check();
    calls.add('login $email');
    if (password != 'correct-horse') throw const ApiException('invalid_credentials');
    return Tokens(access: 'a', refresh: 'r', parentId: 'parent-1', email: email);
  }

  @override
  Future<void> logout({required String accessToken, required String refreshToken}) async => calls.add('logout');

  /// Set to false to simulate an expired/revoked refresh token.
  bool refreshWorks = true;

  @override
  Future<Tokens> refresh({required String refreshToken}) async {
    calls.add('refresh');
    if (!refreshWorks) throw const ApiException('unauthorized', '', 401);
    return Tokens(access: 'a2', refresh: 'r2', parentId: 'parent-1', email: 'test@example.com');
  }
}

/// An in-memory server following the sync rules (docs/01 §8): last write wins
/// for children and preferences, insert-or-ignore for sessions and attempts,
/// pull by sequence number, no echo of what was just pushed. One parent.
class FakeSyncServer implements SyncApi {
  int seq = 0;
  int calls = 0;
  bool offline = false;
  Set<String> validTokens = {'a', 'a2'};
  final children = <String, Map<String, dynamic>>{};
  final prefs = <String, Map<String, dynamic>>{};
  final sessions = <String, Map<String, dynamic>>{};
  final attempts = <String, Map<String, dynamic>>{};
  bool accountDeleted = false;

  /// Activities this server knows (null = all). Others are rejected as unknown.
  Set<String>? knownActivities;

  // Same rule as the server: ties go to the incoming write.
  static bool _newer(Map<String, dynamic> incoming, Map<String, dynamic>? existing) =>
      existing == null ||
      !DateTime.parse(incoming['updated_at'] as String).isBefore(DateTime.parse(existing['updated_at'] as String));

  void _check(String token) {
    calls++;
    if (offline) throw const ApiException('network');
    if (!validTokens.contains(token)) throw const ApiException('unauthorized', '', 401);
  }

  @override
  Future<Map<String, dynamic>> sync(String token, Map<String, dynamic> body) async {
    _check(token);
    final push = body['push'] as Map<String, dynamic>;
    List<Map<String, dynamic>> list(String k) => (push[k] as List).cast<Map<String, dynamic>>();
    final accepted = {'children': <String>[], 'preferences': <String>[], 'sessions': <String>[], 'attempts': <String>[]};
    for (final c in list('children')) {
      final id = c['id'] as String;
      if (_newer(c, children[id]) || (c['deleted_at'] != null && children[id]?['deleted_at'] == null)) {
        children[id] = {...c, 'deleted_at': children[id]?['deleted_at'] ?? c['deleted_at'], '_seq': ++seq};
      }
      accepted['children']!.add(id);
    }
    for (final p in list('preferences')) {
      final id = p['child_id'] as String;
      if (_newer(p, prefs[id])) prefs[id] = {...p, '_seq': ++seq};
      accepted['preferences']!.add(id);
    }
    for (final s in list('sessions')) {
      sessions.putIfAbsent(s['id'] as String, () => {...s, '_seq': ++seq});
      accepted['sessions']!.add(s['id'] as String);
    }
    final rejected = <Map<String, dynamic>>[];
    for (final a in list('attempts')) {
      if (knownActivities != null && !knownActivities!.contains(a['activity_id'])) {
        rejected.add({'entity': 'attempt', 'id': a['id'], 'reason': 'unknown_activity'});
        continue;
      }
      attempts.putIfAbsent(a['id'] as String, () => {...a, '_seq': ++seq});
      accepted['attempts']!.add(a['id'] as String);
    }
    final cursor = body['cursor'] as int? ?? 0;
    List<Map<String, dynamic>> since(Map<String, Map<String, dynamic>> rows, String idKey, String acceptedKey) => [
          for (final r in rows.values)
            if ((r['_seq'] as int) > cursor && !accepted[acceptedKey]!.contains(r[idKey])) {...r}..remove('_seq'),
        ];
    return {
      'cursor': seq,
      'accepted': accepted,
      'rejected': rejected,
      'pull': {
        'children': since(children, 'id', 'children'),
        'preferences': since(prefs, 'child_id', 'preferences'),
        'attempts': since(attempts, 'id', 'attempts'),
      },
      'has_more': false,
    };
  }

  @override
  Future<void> deleteAccount(String token, String password) async {
    _check(token);
    if (password != 'correct-horse') throw const ApiException('invalid_credentials', '', 403);
    children.clear();
    prefs.clear();
    sessions.clear();
    attempts.clear();
    accountDeleted = true;
  }
}

/// SyncService for widget tests: records schedule() calls instead of starting
/// 30-second timers that would outlive the test.
class TestSyncService extends SyncService {
  TestSyncService(super.db, super.api, super.session);

  int scheduled = 0;

  @override
  void schedule([Duration delay = const Duration(seconds: 30)]) => scheduled++;
}

/// Everything a widget test needs: in-memory database, silent audio, fake server.
class Harness {
  Harness._(this.container, this.db, this.audio, this.api, this.session, this.bundle, this.server);

  final ProviderContainer container;
  final AppDatabase db;
  final SilentAudio audio;
  final FakeAuthApi api;
  final Session session;
  final ContentBundle bundle;
  final FakeSyncServer server;

  ChildrenRepository get children => container.read(childrenRepositoryProvider);

  static Future<Harness> create(WidgetTester tester, {bool signedIn = true}) async {
    final bundle = loadRepoContent();
    final db = memoryDb();
    final audio = SilentAudio();
    final api = FakeAuthApi();
    final store = MemoryTokenStore();
    if (signedIn) {
      store.values.addAll({
        'parent_id': 'parent-1',
        'parent_email': 'test@example.com',
        'refresh_token': 'r',
        'access_token': 'a',
      });
    }
    final session = Session(api, store);
    await session.load();
    final server = FakeSyncServer();
    final container = ProviderContainer(overrides: [
      contentProvider.overrideWith((ref) async => bundle),
      databaseProvider.overrideWithValue(db),
      audioProvider.overrideWithValue(audio),
      sessionProvider.overrideWithValue(session),
      syncApiProvider.overrideWithValue(server),
      syncServiceProvider.overrideWith((ref) => TestSyncService(db, server, session)),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    return Harness._(container, db, audio, api, session, bundle, server);
  }

  /// Adds a child (with age-default preferences, optionally overridden).
  Future<String> addChild(String name, {String age = '3-4', ChildPrefs? prefs}) async {
    final id = await children.create(nickname: name, ageRange: age, avatarId: 'lion');
    if (prefs != null) await children.savePrefs(id, prefs);
    return id;
  }

  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AbilityKidsApp()));
    await settle(tester);
  }

  Future<List<AttemptRow>> attempts() => db.select(db.attempts).get();
}

/// Idle animations repeat forever, so pump fixed time instead of pumpAndSettle.
Future<void> settle(WidgetTester tester, [int ms = 1600]) async {
  await tester.pump(Duration(milliseconds: ms));
  // Database streams and post-frame navigation each need another frame.
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  // ...and a page transition started by that navigation must finish.
  await tester.pump(const Duration(milliseconds: 900));
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> tapKey(WidgetTester tester, String key, {int settleMs = 1600}) async {
  final f = find.byKey(ValueKey(key));
  // Lists build lazily: scroll until the widget exists, then into view.
  if (f.evaluate().isEmpty && find.byType(Scrollable).evaluate().isNotEmpty) {
    await tester.scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);
  }
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester, settleMs);
}

/// Gets through the parental gate the way a grown-up would.
Future<void> passGate(WidgetTester tester) async {
  await holdGate(tester);
  await tester.enterGateAnswer(gateAnswer(tester));
  await tester.tap(find.byKey(const ValueKey('gate-key-OK')));
  await settle(tester);
}

/// Press and hold the gate button for 2+ seconds, frame by frame like a real finger.
Future<void> holdGate(WidgetTester tester) async {
  final gesture = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('gate-hold'))));
  for (var i = 0; i < 24; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await gesture.up();
  await tester.pump(const Duration(milliseconds: 200));
}

int gateAnswer(WidgetTester tester) {
  final q = tester.widget<Text>(find.byKey(const ValueKey('gate-question'))).data!;
  final m = RegExp(r'(\d+) × (\d+)').firstMatch(q)!;
  return int.parse(m[1]!) * int.parse(m[2]!);
}

extension GateKeys on WidgetTester {
  Future<void> enterGateAnswer(int answer) async {
    for (final d in '$answer'.split('')) {
      await tap(find.byKey(ValueKey('gate-key-$d')));
      await pump();
    }
  }
}

/// Taps the right answer in a match activity by reading the prompt card,
/// the way a child would (items are picked at random each run).
Future<void> tapCorrectOption(WidgetTester tester, ContentBundle bundle, String activityId, {int settleMs = 1600}) async {
  final activity = bundle.byId(activityId)! as MatchActivity;
  final prompt = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('prompt-card-'));
  for (final item in activity.items) {
    if (find.descendant(of: prompt, matching: find.text(item.prompt.text)).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(ValueKey('option-${item.correct}')));
      await settle(tester, settleMs);
      return;
    }
  }
  fail('No known prompt on screen for $activityId');
}