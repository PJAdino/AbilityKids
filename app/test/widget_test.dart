import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Finder _options() =>
    find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('option-'));

/// Plays the match activity to the end by always tapping the right animal.
Future<void> _playMatchToEnd(WidgetTester tester, Harness h, int rounds) async {
  final items = (h.bundle.byId('animal_find_01')! as dynamic).items as List;
  for (final item in items.take(rounds)) {
    await tester.tap(find.byKey(ValueKey('option-${item.correct}')));
    await settle(tester);
  }
}

void main() {
  group('account', () {
    testWidgets('signed out: consent → register → verify signs in → add first child', (tester) async {
      final h = await Harness.create(tester, signedIn: false);
      await h.launch(tester);
      expect(find.text('AbilityKids'), findsOneWidget);

      await tapKey(tester, 'get-started');
      await tapKey(tester, 'consent-guardian', settleMs: 200);
      await tester.tap(find.byKey(const ValueKey('consent-continue')));
      await settle(tester, 300);
      expect(find.text('Create your account'), findsNothing, reason: 'both boxes are required');
      await tapKey(tester, 'consent-agree', settleMs: 200);
      await tapKey(tester, 'consent-continue');

      await tester.enterText(find.byKey(const ValueKey('email')), 'new@example.com');
      await tester.enterText(find.byKey(const ValueKey('password')), 'correct-horse');
      await tapKey(tester, 'register-submit');
      expect(find.text('Check your email'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('code')), '000000');
      await tapKey(tester, 'verify-submit');
      expect(find.byKey(const ValueKey('form-error')), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('code')), '123456');
      await tapKey(tester, 'verify-submit');
      expect(h.api.calls,
          ['register new@example.com', 'verify new@example.com', 'verify new@example.com', 'login new@example.com']);
      expect(h.session.signedIn, isTrue);
      expect(find.text('Add your first child to start playing.'), findsOneWidget);

      await tapKey(tester, 'add-child');
      await tester.enterText(find.byKey(const ValueKey('nickname')), 'Ami');
      await tapKey(tester, 'age-2-3', settleMs: 200);
      await tapKey(tester, 'avatar-zebra', settleMs: 200);
      await tapKey(tester, 'save-child');
      expect(find.text('Ami'), findsOneWidget);
      final kids = await h.children.children();
      expect((kids.single.nickname, kids.single.ageRange, kids.single.avatarId), ('Ami', '2-3', 'zebra'));
      expect((await h.children.prefs(kids.single.id)).difficulty, Difficulty.supported, reason: 'age 2–3 default');
    });

    testWidgets('login shows a friendly error, then succeeds', (tester) async {
      final h = await Harness.create(tester, signedIn: false);
      await h.launch(tester);
      await tapKey(tester, 'have-account');
      await tester.enterText(find.byKey(const ValueKey('email')), 'p@example.com');
      await tester.enterText(find.byKey(const ValueKey('password')), 'wrong-password');
      await tapKey(tester, 'login-submit');
      expect(find.text("That email and password don't match."), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('password')), 'correct-horse');
      await tapKey(tester, 'login-submit');
      expect(find.text('Grown-ups'), findsOneWidget);
    });

    testWidgets('logout keeping data returns to welcome and keeps profiles', (tester) async {
      final h = await Harness.create(tester);
      await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'grown-ups', settleMs: 400);
      await passGate(tester);
      await tapKey(tester, 'account');
      await tapKey(tester, 'logout', settleMs: 400);
      await tapKey(tester, 'logout-keep');
      expect(h.session.signedIn, isFalse);
      expect(find.text('Get started'), findsOneWidget);
      expect(await h.children.children(), hasLength(1));
    });
  });

  group('parental gate', () {
    testWidgets('a quick tap or a wrong answer gets nowhere; a grown-up gets in', (tester) async {
      final h = await Harness.create(tester);
      await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'grown-ups', settleMs: 400);
      await tester.tap(find.byKey(const ValueKey('gate-hold')));
      await settle(tester, 500);
      expect(find.byKey(const ValueKey('gate-question')), findsNothing, reason: 'a tap is not a 2-second hold');

      await holdGate(tester);
      await tester.enterGateAnswer(gateAnswer(tester) + 1);
      await tapKey(tester, 'gate-key-OK', settleMs: 300);
      expect(find.text('Not quite. Try this one.'), findsOneWidget);
      await tester.enterGateAnswer(gateAnswer(tester));
      await tapKey(tester, 'gate-key-OK');
      expect(find.text('Grown-ups'), findsOneWidget);
    });
  });

  group('child mode', () {
    testWidgets('one child: straight to the world; play → star, new sticker, sticker book', (tester) async {
      final h = await Harness.create(tester);
      final id = await h.addChild('Ami');
      await h.launch(tester);
      expect(find.byKey(const ValueKey('place-animal_village')), findsOneWidget,
          reason: "who's playing is skipped for one child");

      await tapKey(tester, 'place-animal_village');
      await tapKey(tester, 'activity-animal_find_01');
      await _playMatchToEnd(tester, h, 4);
      expect(find.text('All done!'), findsOneWidget);
      await settle(tester);
      expect(find.text('New sticker!'), findsOneWidget);

      final rows = await h.attempts();
      expect((rows.single.childId, rows.single.outcome), (id, 'completed'));

      await tapKey(tester, 'finish-home-button');
      await tapKey(tester, 'home-button');
      expect(find.descendant(of: find.byKey(const ValueKey('star-count')), matching: find.text('1')), findsOneWidget);
      await tapKey(tester, 'place-stickers');
      expect(find.byKey(const ValueKey('sticker-sticker_elephant-earned')), findsOneWidget);
      expect(find.byKey(const ValueKey('sticker-sticker_soap-locked')), findsOneWidget);
    });

    testWidgets('two children with different settings play differently', (tester) async {
      final h = await Harness.create(tester);
      final ami = await h.addChild('Ami', prefs: const ChildPrefs(difficulty: Difficulty.supported));
      final bo = await h.addChild('Bo', prefs: const ChildPrefs(difficulty: Difficulty.advanced));
      await h.launch(tester);
      expect(find.text("Who's playing?"), findsOneWidget);

      await tapKey(tester, 'child-$ami');
      await tapKey(tester, 'place-animal_village');
      await tapKey(tester, 'activity-animal_find_01');
      expect(_options(), findsNWidgets(2));
      await tapKey(tester, 'home-button');
      await tapKey(tester, 'home-button');
      await tapKey(tester, 'switch-child');

      await tapKey(tester, 'child-$bo');
      await tapKey(tester, 'place-animal_village');
      await tapKey(tester, 'activity-animal_find_01');
      expect(_options(), findsNWidgets(4));
      await tapKey(tester, 'home-button');

      final rows = await h.attempts();
      expect(rows.map((r) => (r.childId, r.outcome, r.difficulty)).toSet(), {
        (ami, 'not_completed', 'supported'),
        (bo, 'not_completed', 'advanced'),
      });
    });

    testWidgets('settings saved in the grown-ups area are stored per child', (tester) async {
      final h = await Harness.create(tester);
      final id = await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'grown-ups', settleMs: 400);
      await passGate(tester);
      await tapKey(tester, 'settings-$id');
      expect(find.byKey(const ValueKey('live-preview')), findsOneWidget);
      await tapKey(tester, 'pref-How hard-Harder', settleMs: 400);
      await tapKey(tester, 'pref-Sounds-Off', settleMs: 400);
      final p = await h.children.prefs(id);
      expect((p.difficulty, p.soundEffects), (Difficulty.advanced, SoundLevel.muted));
    });

    testWidgets('sequence: routine shown first, then played and saved', (tester) async {
      final h = await Harness.create(tester);
      await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'place-daily_life_town');
      await tapKey(tester, 'activity-routine_wash_hands');
      expect(find.text('Watch me first.'), findsOneWidget);
      await settle(tester, 8000);
      for (final s in ['tap_on', 'soap', 'dry']) {
        await tapKey(tester, 'step-$s', settleMs: 700);
      }
      await settle(tester);
      expect(find.text('All done!'), findsOneWidget);
      expect((await h.attempts()).single.outcome, 'completed');
    });

    testWidgets('talk board speaks and records nothing', (tester) async {
      final h = await Harness.create(tester);
      await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'place-talk');
      await tapKey(tester, 'tile-water', settleMs: 800);
      expect(find.text('I want water'), findsOneWidget);
      expect(h.audio.played, contains('audio/en/i_want_water.wav'));
      expect(await h.attempts(), isEmpty);
    });

    testWidgets('after 5 activities: time for a break; carrying on needs a grown-up', (tester) async {
      final h = await Harness.create(tester);
      await h.addChild('Ami');
      await h.launch(tester);
      await tapKey(tester, 'place-animal_village');
      for (var i = 0; i < 5; i++) {
        await tapKey(tester, 'activity-animal_find_01');
        await tapKey(tester, 'home-button');
      }
      expect(find.text('Time for a break.'), findsOneWidget);
      await tapKey(tester, 'keep-playing', settleMs: 400);
      await passGate(tester);
      expect(find.byKey(const ValueKey('place-animal_village')), findsOneWidget);
    });
  });
}
