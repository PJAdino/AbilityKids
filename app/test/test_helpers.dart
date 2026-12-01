import 'dart:io';

import 'package:abilitykids/core/audio.dart';
import 'package:abilitykids/data/api/auth_api.dart';
import 'package:abilitykids/data/auth/session.dart';
import 'package:abilitykids/data/children_repository.dart';
import 'package:abilitykids/data/content/content_repository.dart';
import 'package:abilitykids/data/db/database.dart';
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
}

/// Everything a widget test needs: in-memory database, silent audio, fake server.
class Harness {
  Harness._(this.container, this.db, this.audio, this.api, this.session, this.bundle);

  final ProviderContainer container;
  final AppDatabase db;
  final SilentAudio audio;
  final FakeAuthApi api;
  final Session session;
  final ContentBundle bundle;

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
    final container = ProviderContainer(overrides: [
      contentProvider.overrideWith((ref) async => bundle),
      databaseProvider.overrideWithValue(db),
      audioProvider.overrideWithValue(audio),
      sessionProvider.overrideWithValue(session),
    ]);
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    return Harness._(container, db, audio, api, session, bundle);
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
