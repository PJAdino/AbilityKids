// Renders real screens to PNG for review without a phone.
//
//   $env:SCREENSHOTS=1; flutter test test/screenshots_test.dart --update-goldens
//
// Output: test/screenshots/*.png (git-ignored). Skipped in normal test runs and CI.
import 'dart:io';

import 'package:abilitykids/core/audio.dart';
import 'package:abilitykids/data/content/content_repository.dart';
import 'package:abilitykids/data/db/database.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/features/playground/playground_prefs.dart';
import 'package:abilitykids/main.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

final _enabled = Platform.environment['SCREENSHOTS'] == '1';

void main() {
  final bundle = loadRepoContent();

  setUpAll(() async {
    if (!_enabled) return;
    final baloo = FontLoader('Baloo2')..addFont(rootBundle.load('assets/fonts/Baloo2-Variable.ttf'));
    await baloo.load();
    final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? r'C:\src\flutter';
    final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
      await loader.load();
    }
  });

  Future<void> boot(WidgetTester tester, {ChildPrefs prefs = const ChildPrefs()}) async {
    tester.view.physicalSize = const Size(1080, 2340); // Redmi 13C-class phone
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    addTearDown(db.close);
    final container = ProviderContainer(overrides: [
      contentProvider.overrideWith((ref) async => bundle),
      databaseProvider.overrideWithValue(db),
      audioProvider.overrideWithValue(SilentAudio()),
    ]);
    addTearDown(container.dispose);
    container.read(playgroundPrefsProvider.notifier).update((_) => prefs);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AbilityKidsApp()));
    await tester.pump(const Duration(milliseconds: 500));
    await _precache(tester);
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await _precache(tester);
    await tester.pump(const Duration(milliseconds: 1200));
    await expectLater(find.byType(AbilityKidsApp), matchesGoldenFile('screenshots/$name.png'));
  }

  Future<void> open(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(ValueKey('activity-$id')));
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('01 playground', (tester) async {
    await boot(tester);
    await shot(tester, '01_playground');
  }, skip: !_enabled);

  testWidgets('02 match + 03 hint + 04 demonstration', (tester) async {
    await boot(tester, prefs: const ChildPrefs(difficulty: Difficulty.advanced));
    await open(tester, 'animal_find_01');
    await shot(tester, '02_match');
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byKey(const ValueKey('option-lion')));
      await tester.pump(const Duration(milliseconds: 600));
    }
    await shot(tester, '03_match_hint');
    await tester.tap(find.byKey(const ValueKey('option-lion')));
    await tester.pump(const Duration(milliseconds: 600));
    final other = find.byWidgetPredicate((w) {
      final k = w.key;
      return k is ValueKey<String> && k.value.startsWith('option-') && k.value != 'option-elephant' && k.value != 'option-lion';
    });
    await tester.tap(other.first);
    await tester.pump(const Duration(milliseconds: 600));
    await shot(tester, '04_match_demonstration');
  }, skip: !_enabled);

  testWidgets('05 sequence demo + sequence', (tester) async {
    await boot(tester);
    await open(tester, 'routine_wash_hands');
    await tester.pump(const Duration(milliseconds: 3000));
    await shot(tester, '05a_sequence_watch_first');
    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.byKey(const ValueKey('step-tap_on')));
    await tester.pump(const Duration(milliseconds: 900));
    await shot(tester, '05_sequence');
  }, skip: !_enabled);

  testWidgets('06 talk board + 07 speaking', (tester) async {
    await boot(tester);
    await open(tester, 'talk_board_basic');
    await shot(tester, '06_talk_board');
    await tester.tap(find.byKey(const ValueKey('tile-water')));
    await tester.pump(const Duration(milliseconds: 700));
    await shot(tester, '07_talk_speaking');
  }, skip: !_enabled);

  testWidgets('09 word prompt + 10 listen prompt', (tester) async {
    await boot(tester);
    await open(tester, 'animal_find_01');
    await tester.tap(find.byKey(const ValueKey('option-elephant')));
    await tester.pump(const Duration(milliseconds: 1700));
    await shot(tester, '09_match_word_prompt');
  }, skip: !_enabled);

  testWidgets('10 listen prompt', (tester) async {
    await boot(tester, prefs: const ChildPrefs(difficulty: Difficulty.advanced));
    await open(tester, 'animal_find_01');
    await tester.tap(find.byKey(const ValueKey('option-elephant')));
    await tester.pump(const Duration(milliseconds: 1700));
    await shot(tester, '10_match_listen_prompt');
  }, skip: !_enabled);

  testWidgets('11 supported sequence ghosts', (tester) async {
    await boot(tester, prefs: const ChildPrefs(difficulty: Difficulty.supported));
    await open(tester, 'routine_wash_hands');
    await tester.pump(const Duration(seconds: 8));
    await shot(tester, '11_sequence_supported_ghosts');
  }, skip: !_enabled);

  testWidgets('08 all done', (tester) async {
    await boot(tester, prefs: const ChildPrefs(difficulty: Difficulty.supported, animations: MotionLevel.off));
    await open(tester, 'routine_wash_hands');
    await tester.pump(const Duration(seconds: 7));
    for (final s in ['tap_on', 'soap']) {
      await tester.tap(find.byKey(ValueKey('step-$s')));
      await tester.pump(const Duration(milliseconds: 1200));
    }
    await shot(tester, '08_all_done');
  }, skip: !_enabled);
}

Future<void> _precache(WidgetTester tester) async {
  final element = tester.element(find.byType(AbilityKidsApp));
  final manifest = await tester.runAsync(() => AssetManifest.loadFromAssetBundle(rootBundle));
  final images = manifest!.listAssets().where((p) => p.endsWith('.png'));
  await tester.runAsync(() async {
    for (final p in images) {
      await precacheImage(AssetImage(p), element);
    }
  });
}
