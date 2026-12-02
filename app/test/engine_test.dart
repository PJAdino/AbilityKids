import 'dart:math';

import 'package:abilitykids/data/content/models.dart';
import 'package:abilitykids/features/activity/engine/activity_run.dart';
import 'package:abilitykids/features/activity/engine/ladder.dart';
import 'package:abilitykids/features/activity/engine/preferences.dart';
import 'package:abilitykids/features/activity/engine/presentation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

PresentationConfig cfg([ChildPrefs prefs = const ChildPrefs()]) =>
    PresentationConfig.from(prefs, systemReduceMotion: false);

void main() {
  final bundle = loadRepoContent();
  final match = bundle.byId('animal_find_01')! as MatchActivity;
  final sequence = bundle.byId('routine_wash_hands')! as SequenceActivity;

  group('HelpLadder (design §6.3)', () {
    test('standard: retry, hint, fewer choices, then demonstrate', () {
      const l = HelpLadder(hintAfterWrong: 2, autoAdapt: true);
      expect([1, 2, 3, 4, 5].map(l.afterWrong), [
        HelpStep.retry,
        HelpStep.hint,
        HelpStep.fewerChoices,
        HelpStep.demonstrate,
        HelpStep.demonstrate,
      ]);
    });

    test('supported: hint after the first wrong try', () {
      const l = HelpLadder(hintAfterWrong: 1, autoAdapt: true);
      expect(l.afterWrong(1), HelpStep.hint);
    });

    test('auto-adapt off: only retry and hint, repeating', () {
      const l = HelpLadder(hintAfterWrong: 2, autoAdapt: false);
      expect([1, 2, 3, 4, 9].map(l.afterWrong),
          [HelpStep.retry, HelpStep.hint, HelpStep.hint, HelpStep.hint, HelpStep.hint]);
    });
  });

  group('PresentationConfig (design §6.1)', () {
    test('difficulty supplies defaults', () {
      final s = cfg(const ChildPrefs(difficulty: Difficulty.supported));
      expect((s.choicesShown, s.sequenceSteps, s.hintAfterWrong, s.itemsPerActivity), (2, 2, 1, 3));
      final a = cfg(const ChildPrefs(difficulty: Difficulty.advanced));
      expect((a.choicesShown, a.sequenceSteps, a.hintAfterWrong, a.itemsPerActivity), (4, 4, 2, 5));
    });

    test('choice count overrides difficulty', () {
      expect(cfg(const ChildPrefs(difficulty: Difficulty.supported, choiceCount: 4)).choicesShown, 4);
    });

    test('age 2-3 defaults to supported', () {
      expect(ChildPrefs.defaultsForAge('2-3').difficulty, Difficulty.supported);
      expect(ChildPrefs.defaultsForAge('4-5').difficulty, Difficulty.standard);
    });

    test('OS reduce-motion lowers normal animations to reduced, never raises off', () {
      expect(PresentationConfig.from(const ChildPrefs(), systemReduceMotion: true).motion, MotionLevel.reduced);
      expect(
        PresentationConfig.from(const ChildPrefs(animations: MotionLevel.off), systemReduceMotion: true).motion,
        MotionLevel.off,
      );
    });

    test('sequence uses core steps below full length, in order', () {
      final item = sequence.items.first;
      expect(cfg().stepsFor(item).map((s) => s.id), ['tap_on', 'soap', 'dry']);
      expect(cfg(const ChildPrefs(difficulty: Difficulty.supported)).stepsFor(item).map((s) => s.id),
          ['tap_on', 'soap']);
      expect(cfg(const ChildPrefs(difficulty: Difficulty.advanced)).stepsFor(item).length, 4);
    });
  });

  group('ActivityRun: match', () {
    ActivityRun newRun([ChildPrefs prefs = const ChildPrefs()]) => ActivityRun(match, cfg(prefs), random: Random(1));

    test('builds rounds from config with the correct option always shown', () {
      final run = newRun();
      expect(run.roundCount, 4);
      for (final r in run.rounds) {
        expect(r.options.length, 3);
        expect(r.options.map((o) => o.id), contains(r.correctId));
      }
    });

    test('all correct first time → completed, independent', () {
      final run = newRun();
      for (var i = 0; i < run.roundCount; i++) {
        final res = run.tap(run.round.correctId);
        expect(res, isA<Correct>());
        expect((res as Correct).lastRound, i == run.roundCount - 1);
        run.advance();
      }
      expect(run.phase, RunPhase.complete);
      final r = run.result;
      expect(r.outcome, 'completed');
      expect(r.assistance, Assistance.independent);
      expect((r.itemsTotal, r.itemsIndependent, r.choicesReduced), (4, 4, false));
    });

    test('wrong taps climb the ladder; fewer choices removes a distractor; run records the highest help', () {
      final run = newRun(const ChildPrefs(difficulty: Difficulty.advanced)); // 4 options
      final wrong = run.round.options.firstWhere((o) => o.id != run.round.correctId).id;
      expect((run.tap(wrong) as Wrong).help, HelpStep.retry);
      expect((run.tap(wrong) as Wrong).help, HelpStep.hint);
      expect((run.tap(wrong) as Wrong).help, HelpStep.fewerChoices);
      expect(run.round.removed, {wrong});
      expect(run.round.visible.length, 3);
      expect(run.tap(wrong), isA<Ignored>(), reason: 'removed cards cannot be tapped');
      final other = run.round.visible.firstWhere((o) => o.id != run.round.correctId).id;
      expect((run.tap(other) as Wrong).help, HelpStep.demonstrate);
      expect(run.round.demonstrating, isTrue);
      run.tap(run.round.correctId);
      run.advance();
      while (run.phase == RunPhase.playing) {
        run.tap(run.round.correctId);
        run.advance();
      }
      final r = run.result;
      expect(r.assistance, Assistance.demonstration);
      expect((r.itemsTotal, r.itemsIndependent, r.choicesReduced), (5, 4, true));
    });

    test('fewer choices never drops below two options', () {
      final run = newRun(const ChildPrefs(difficulty: Difficulty.supported)); // 2 options, hint after 1
      final wrong = run.round.options.firstWhere((o) => o.id != run.round.correctId).id;
      run.tap(wrong); // hint
      run.tap(wrong); // hint
      expect((run.tap(wrong) as Wrong).help, HelpStep.hint, reason: 'already at 2 options');
      expect(run.round.visible.length, 2);
    });

    test('prompt builds from picture to word to voice (user feedback)', () {
      List<PromptMode> modes(ChildPrefs p) => newRun(p).rounds.map((r) => r.promptMode).toList();
      expect(modes(const ChildPrefs(difficulty: Difficulty.supported)), everyElement(PromptMode.picture));
      expect(modes(const ChildPrefs()), [PromptMode.picture, PromptMode.word, PromptMode.word, PromptMode.word]);
      expect(modes(const ChildPrefs(difficulty: Difficulty.advanced)).skip(1), everyElement(PromptMode.voice));
      expect(modes(const ChildPrefs(difficulty: Difficulty.advanced, instructions: Channel.visual)).skip(1),
          everyElement(PromptMode.word), reason: 'voice-only needs audio');
    });

    test('taps are ignored while celebrating', () {
      final run = newRun();
      run.tap(run.round.correctId);
      expect(run.tap(run.round.correctId), isA<Ignored>());
    });

    test('abandon midway → not_completed with assistance so far', () {
      final run = newRun();
      run.tap(run.round.correctId);
      run.advance();
      run.tap(run.round.options.firstWhere((o) => o.id != run.round.correctId).id);
      run.abandon();
      final r = run.result;
      expect(r.outcome, 'not_completed');
      expect(r.assistance, Assistance.retry);
      expect((r.itemsTotal, r.itemsIndependent), (4, 1));
    });

    test('abandon immediately → assistance none', () {
      final run = newRun()..abandon();
      expect(run.result.assistance, Assistance.none);
      expect(run.result.itemsIndependent, 0);
    });
  });

  group('ActivityRun: sequence', () {
    test('cards never start in order; slots accept steps in order', () {
      for (var seed = 0; seed < 20; seed++) {
        final run = ActivityRun(sequence, cfg(), random: Random(seed));
        expect(run.sequenceCards.map((c) => c.id), isNot(run.sequenceSteps.map((c) => c.id)));
      }
      final run = ActivityRun(sequence, cfg(), random: Random(3));
      expect(run.phase, RunPhase.watching, reason: 'the routine is modelled first');
      expect(run.tap('tap_on'), isA<Ignored>(), reason: 'no taps while watching');
      run.startPlaying();
      expect(run.roundCount, 3);
      expect(run.tap('dry'), isA<Wrong>(), reason: 'dry is not first');
      for (final step in ['tap_on', 'soap', 'dry']) {
        expect(run.tap(step), isA<Correct>());
        run.advance();
      }
      expect(run.placed, ['tap_on', 'soap', 'dry']);
      expect(run.result.outcome, 'completed');
      expect(run.result.assistance, Assistance.retry);
      expect(run.result.itemsIndependent, 2);
    });

    test('watch again is allowed until the first card is placed', () {
      final run = ActivityRun(sequence, cfg(), random: Random(3))..startPlaying();
      expect(run.watchAgain(), isTrue);
      expect(run.phase, RunPhase.watching);
      run
        ..startPlaying()
        ..tap('tap_on')
        ..advance();
      expect(run.watchAgain(), isFalse);
    });

    test('later slots only offer unplaced cards', () {
      final run = ActivityRun(sequence, cfg(), random: Random(3))..startPlaying();
      run.tap('tap_on');
      run.advance();
      expect(run.round.options.map((o) => o.id), isNot(contains('tap_on')));
      expect(run.tap('tap_on'), isA<Ignored>());
    });
  });

  test('every activity plays to the end at every difficulty, within server limits', () {
    for (final activity in bundle.activities.where((a) => a is! ChoiceBoardActivity)) {
      // The server's bound for items_total (backend seed: _item_count).
      final serverMax = switch (activity) {
        SequenceActivity(:final items) => items.map((i) => i.steps.length).reduce((a, b) => a > b ? a : b),
        MatchActivity(:final items) => items.length,
        ChoiceBoardActivity() => 0,
      };
      for (final d in Difficulty.values) {
        final run = ActivityRun(activity, cfg(ChildPrefs(difficulty: d)), random: Random(7))..startPlaying();
        var guard = 0;
        while (!run.finished && guard++ < 50) {
          expect(run.tap(run.round.correctId), isA<Correct>(), reason: '${activity.id} $d');
          run.advance();
        }
        final r = run.result;
        expect(r.outcome, 'completed', reason: '${activity.id} $d');
        expect(r.itemsTotal, inInclusiveRange(1, serverMax), reason: '${activity.id} $d');
        if (activity is MatchActivity) {
          for (final round in run.rounds) {
            expect(round.options.length, run.config.choicesShown, reason: '${activity.id} needs enough options');
          }
        }
      }
    }
  });

  test('match rounds are picked at random, so runs vary', () {
    final firsts = {
      for (var seed = 0; seed < 12; seed++) ActivityRun(match, cfg(), random: Random(seed)).rounds.first.correctId,
    };
    expect(firsts.length, greaterThan(1));
  });

  test('choice board has no run (not scored, design D4)', () {
    expect(() => ActivityRun(bundle.byId('talk_board_basic')!, cfg()), throwsArgumentError);
  });
}
