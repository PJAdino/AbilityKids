// Renders real screens to PNG for review without a phone.
//
//   $env:SCREENSHOTS=1; flutter test test/screenshots_test.dart --update-goldens
//
// Output: test/screenshots/*.png (git-ignored). Skipped in normal test runs and CI.
import 'dart:io';

import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

final _enabled = Platform.environment['SCREENSHOTS'] == '1';

void main() {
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

  Future<void> shot(WidgetTester tester, String name) async {
    await _precache(tester);
    await tester.pump(const Duration(milliseconds: 1200));
    await expectLater(find.byType(AbilityKidsApp), matchesGoldenFile('screenshots/$name.png'));
  }

  testWidgets('account screens', (tester) async {
    final h = await Harness.create(tester, signedIn: false);
    await h.launch(tester);
    await shot(tester, '20_welcome');
    await tapKey(tester, 'get-started');
    await shot(tester, '21_consent');
  }, skip: !_enabled);

  testWidgets('grown-ups area', (tester) async {
    final h = await Harness.create(tester);
    final ami = await h.addChild('Ami', age: '2-3');
    await h.addChild('Bo', age: '4-5');
    await h.launch(tester);
    await shot(tester, '22_whos_playing');
    await tapKey(tester, 'grown-ups', settleMs: 400);
    await holdGate(tester);
    await shot(tester, '23_parental_gate');
    await tester.enterGateAnswer(gateAnswer(tester));
    await tapKey(tester, 'gate-key-OK');
    await shot(tester, '24_children_list');
    await tapKey(tester, 'settings-$ami');
    await shot(tester, '25_child_settings');
  }, skip: !_enabled);

  testWidgets('progress dashboard + account', (tester) async {
    final h = await Harness.create(tester);
    final id = await h.addChild('Ami');
    await h.launch(tester);
    await tapKey(tester, 'place-animal_village');
    await tapKey(tester, 'activity-animal_find_01');
    for (var i = 0; i < 4; i++) {
      await tapCorrectOption(tester, h.bundle, 'animal_find_01');
    }
    await tapKey(tester, 'finish-home-button');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'grown-ups', settleMs: 400);
    await passGate(tester);
    await tapKey(tester, 'progress-$id');
    await shot(tester, '31_progress');
  }, skip: !_enabled);

  testWidgets('child world, place, finish with sticker, sticker book', (tester) async {
    final h = await Harness.create(tester);
    await h.addChild('Ami', prefs: const ChildPrefs(difficulty: Difficulty.supported));
    await h.launch(tester);
    await shot(tester, '26_world');
    await tapKey(tester, 'place-animal_village');
    await shot(tester, '27_animal_village');
    await tapKey(tester, 'activity-animal_find_01');
    for (var i = 0; i < 3; i++) {
      await tapCorrectOption(tester, h.bundle, 'animal_find_01');
    }
    await settle(tester);
    await shot(tester, '28_finish_new_sticker');
    await tapKey(tester, 'finish-home-button');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'place-stickers');
    await shot(tester, '29_sticker_book');
  }, skip: !_enabled);

  testWidgets('content pack', (tester) async {
    final h = await Harness.create(tester);
    await h.addChild('Ami', prefs: const ChildPrefs(difficulty: Difficulty.advanced));
    await h.launch(tester);
    await shot(tester, '40_world');
    await tapKey(tester, 'place-daily_life_town');
    await shot(tester, '41_daily_life_town');
    await tapKey(tester, 'activity-feelings_01');
    await shot(tester, '42_feelings');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'place-number_garden');
    await shot(tester, '43_number_garden');
    await tapKey(tester, 'activity-counting_mangoes_01');
    await shot(tester, '44_counting');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'home-button');
    await tapKey(tester, 'place-talk');
    await shot(tester, '45_talk_board');
  }, skip: !_enabled);

  testWidgets('break screen', (tester) async {
    final h = await Harness.create(tester);
    await h.addChild('Ami');
    await h.launch(tester);
    await tapKey(tester, 'place-animal_village');
    for (var i = 0; i < 5; i++) {
      await tapKey(tester, 'activity-animal_find_01');
      await tapKey(tester, 'home-button');
    }
    await shot(tester, '30_break');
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
