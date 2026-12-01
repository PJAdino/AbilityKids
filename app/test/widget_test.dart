import 'package:abilitykids/core/audio.dart';
import 'package:abilitykids/data/content/content_repository.dart';
import 'package:abilitykids/data/db/database.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/features/playground/playground_prefs.dart';
import 'package:abilitykids/main.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  final bundle = loadRepoContent();
  late AppDatabase db;
  late SilentAudio audio;

  setUp(() {
    db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    audio = SilentAudio();
  });
  tearDown(() => db.close());

  Future<ProviderContainer> launch(WidgetTester tester, {ChildPrefs prefs = const ChildPrefs()}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        contentProvider.overrideWith((ref) async => bundle),
        databaseProvider.overrideWithValue(db),
        audioProvider.overrideWithValue(audio),
      ],
    );
    addTearDown(container.dispose);
    container.read(playgroundPrefsProvider.notifier).update((_) => prefs);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AbilityKidsApp()));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return container;
  }

  Future<void> settle(WidgetTester tester, [int ms = 1600]) async {
    // Idle animations repeat forever, so pump fixed time instead of pumpAndSettle.
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Future<void> open(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(ValueKey('activity-$id')));
    await settle(tester);
  }

  testWidgets('playground lists the three activities', (tester) async {
    await launch(tester);
    for (final a in bundle.activities) {
      expect(find.byKey(ValueKey('activity-${a.id}')), findsOneWidget, reason: a.id);
    }
    await tester.scrollUntilVisible(find.text('Nothing yet. Play an activity.'), 400);
  });

  testWidgets('match: play to the end, see the finish panel, attempt is saved', (tester) async {
    await launch(tester);
    await open(tester, 'animal_find_01');
    expect(audio.played, contains('audio/en/find_the_animal.wav'));

    // Standard difficulty: 4 items, 3 options each. Round 1 matches pictures,
    // later rounds show only the word. Tap the right animal each time.
    for (final (i, item) in bundle.byId('animal_find_01')!.let((a) => (a as dynamic).items as List).take(4).indexed) {
      expect(find.byKey(ValueKey(i == 0 ? 'prompt-card-picture' : 'prompt-card-word')), findsOneWidget, reason: 'round $i');
      await tester.tap(find.byKey(ValueKey('option-${item.correct}')));
      await settle(tester);
    }
    expect(find.text('All done!'), findsOneWidget);
    expect(audio.played, contains('sfx:celebrate'));

    final rows = await db.select(db.attempts).get();
    expect(rows, hasLength(1));
    expect(rows.single.outcome, 'completed');
    expect(rows.single.assistance, 'independent');
    expect((rows.single.itemsTotal, rows.single.itemsIndependent), (4, 4));

    await tester.tap(find.byKey(const ValueKey('finish-home-button')));
    await settle(tester);
    await tester.scrollUntilVisible(find.textContaining('Find the animal: completed, 4/4 on their own'), 400);
  });

  testWidgets('match: wrong taps get gentle help, never a failure', (tester) async {
    await launch(tester, prefs: const ChildPrefs(difficulty: Difficulty.advanced));
    await open(tester, 'animal_find_01');
    // First item: elephant. Tap a wrong animal twice → retry, then hint.
    const wrong = 'lion';
    await tester.tap(find.byKey(const ValueKey('option-$wrong')));
    await settle(tester, 600);
    final tryAgain = bundle.voice['try_again']!.map((l) => l.text);
    expect(find.byWidgetPredicate((w) => w is Text && tryAgain.contains(w.data)), findsOneWidget);
    expect(audio.played, contains('sfx:gentle'));
    await tester.tap(find.byKey(const ValueKey('option-$wrong')));
    await settle(tester, 600);
    expect(find.text('Look at the elephant'), findsOneWidget);
    expect(audio.played, contains('audio/en/hint_look_elephant.wav'));
  });

  testWidgets('leaving early records not_completed', (tester) async {
    await launch(tester);
    await open(tester, 'animal_find_01');
    await tester.tap(find.byKey(const ValueKey('home-button')));
    await settle(tester);
    final rows = await db.select(db.attempts).get();
    expect(rows.single.outcome, 'not_completed');
    expect(rows.single.assistance, 'none');
  });

  testWidgets('sequence: routine is shown first, then tap steps in order', (tester) async {
    await launch(tester);
    await open(tester, 'routine_wash_hands');
    // "Watch me first": steps are shown and spoken in order; taps do nothing yet.
    expect(find.text('Watch me first.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('step-dry')), warnIfMissed: false);
    await settle(tester, 2000);
    expect(audio.played, containsAllInOrder(['audio/en/ui/watch_first.wav', 'audio/en/turn_on_tap.wav']));
    await settle(tester, 6000);
    expect(find.text("Now it's your turn!"), findsOneWidget);
    expect(audio.played, isNot(contains('sfx:gentle')), reason: 'the early tap was ignored');
    for (final step in ['tap_on', 'soap', 'dry']) {
      await tester.tap(find.byKey(ValueKey('step-$step')));
      await settle(tester, 700);
    }
    await settle(tester);
    expect(find.text('All done!'), findsOneWidget);
    final row = (await db.select(db.attempts).get()).single;
    expect((row.activityId, row.outcome, row.itemsTotal), ('routine_wash_hands', 'completed', 3));
  });

  testWidgets('talk board: tap a tile, it speaks; nothing is recorded', (tester) async {
    await launch(tester);
    await open(tester, 'talk_board_basic');
    await tester.tap(find.byKey(const ValueKey('tile-water')));
    await settle(tester, 800);
    expect(find.text('I want water'), findsOneWidget);
    expect(audio.played, contains('audio/en/i_want_water.wav'));
    await tester.tap(find.byKey(const ValueKey('speaking-overlay')));
    await settle(tester, 600);
    expect(await db.select(db.attempts).get(), isEmpty);
  });

  testWidgets('settings change the activity: supported shows 2 choices, muted plays no sounds', (tester) async {
    await launch(tester, prefs: const ChildPrefs(difficulty: Difficulty.supported, soundEffects: SoundLevel.muted));
    await open(tester, 'animal_find_01');
    expect(find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('option-')),
        findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('option-elephant')));
    await settle(tester);
    expect(audio.played.where((p) => p.startsWith('sfx:')), isEmpty);
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
