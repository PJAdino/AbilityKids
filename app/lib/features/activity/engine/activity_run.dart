import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../data/content/models.dart';
import 'ladder.dart';
import 'preferences.dart';
import 'presentation.dart';

/// Lifecycle of one play-through (docs/01 §6.2). Pure Dart: the screens render
/// it and decide timing; this class decides what is correct and what help to give.
enum RunPhase {
  /// Sequence only: the routine is being shown in order before the child tries
  /// ("watch me first"). The screen plays it, then calls [ActivityRun.startPlaying].
  watching,

  /// Waiting for the child to tap.
  playing,

  /// Just answered a round correctly; the screen celebrates, then calls [ActivityRun.advance].
  celebrating,

  /// Every round done. Written as `completed`.
  complete,

  /// Child left early. Written as `not_completed`.
  abandoned,
}

/// How a match round asks its question. Builds from matching identical pictures
/// to recognising a spoken or written word (user feedback, 2026-12-01).
enum PromptMode {
  /// Picture + word + voice: match two identical pictures.
  picture,

  /// Word + voice, no picture: "find the lion" means knowing what a lion looks like.
  word,

  /// Voice only (a big "listen" button).
  voice,
}

/// One thing to answer: a match item, or one slot of a sequence.
class Round {
  Round({required this.correctId, required this.options, this.prompt, this.hint, this.promptMode = PromptMode.picture});

  final String correctId;

  /// Cards on screen for this round, in display order.
  final List<PictureCard> options;
  final MediaRef? prompt;
  final MediaRef? hint;
  final PromptMode promptMode;

  final Set<String> removed = {};
  int wrongTries = 0;
  Assistance assistance = Assistance.none;
  HelpStep? help;
  String? lastWrongId;

  PictureCard get correct => options.firstWhere((o) => o.id == correctId);
  List<PictureCard> get visible => options.where((o) => !removed.contains(o.id)).toList();
  bool get demonstrating => help == HelpStep.demonstrate;
  bool get hinting => help != null && help != HelpStep.retry;
}

sealed class TapResult {
  const TapResult();
}

class Correct extends TapResult {
  const Correct({required this.lastRound});
  final bool lastRound;
}

class Wrong extends TapResult {
  const Wrong(this.help);
  final HelpStep help;
}

class Ignored extends TapResult {
  const Ignored();
}

/// What gets written to the `attempts` table.
class AttemptResult {
  const AttemptResult({
    required this.outcome,
    required this.assistance,
    required this.itemsTotal,
    required this.itemsIndependent,
    required this.choicesReduced,
    required this.startedAt,
    required this.endedAt,
  });

  /// `completed` or `not_completed`.
  final String outcome;
  final Assistance assistance;
  final int itemsTotal;
  final int itemsIndependent;
  final bool choicesReduced;
  final DateTime startedAt;
  final DateTime endedAt;
}

class ActivityRun extends ChangeNotifier {
  ActivityRun(this.activity, this.config, {Random? random, DateTime Function()? clock})
      : _random = random ?? Random(),
        _clock = clock ?? DateTime.now,
        ladder = HelpLadder(hintAfterWrong: config.hintAfterWrong, autoAdapt: config.autoAdapt) {
    startedAt = _clock();
    _rounds = switch (activity) {
      // A random pick each run, so rounds vary as activities grow (content pack).
      MatchActivity(:final items) => [
          for (final (i, item) in (List.of(items)..shuffle(_random)).take(config.itemsPerActivity).indexed)
            _matchRound(item, _promptModeFor(i)),
        ],
      SequenceActivity(:final items) => _sequenceRounds(items.first),
      ChoiceBoardActivity() => throw ArgumentError('The choice board is not scored and has no run'),
    };
    if (isSequence) _phase = RunPhase.watching;
  }

  /// Round 1 always matches pictures. After that, standard asks with the word
  /// (and voice), advanced with the voice alone. Supported stays with pictures.
  /// Voice-only needs audio instructions; without them it falls back to the word.
  PromptMode _promptModeFor(int index) {
    if (index == 0 || config.difficulty == Difficulty.supported) return PromptMode.picture;
    if (config.difficulty == Difficulty.advanced && config.instructions.hasAudio) return PromptMode.voice;
    return PromptMode.word;
  }

  final ActivityDef activity;
  final PresentationConfig config;
  final HelpLadder ladder;
  final Random _random;
  final DateTime Function() _clock;

  late final DateTime startedAt;
  DateTime? endedAt;
  late final List<Round> _rounds;
  int _index = 0;
  RunPhase _phase = RunPhase.playing;

  /// Sequence only: all cards in their shuffled display order, and the ids placed so far.
  List<PictureCard> sequenceCards = const [];
  final List<String> placed = [];

  RunPhase get phase => _phase;
  int get roundIndex => _index;
  int get roundCount => _rounds.length;
  Round get round => _rounds[_index];
  List<Round> get rounds => List.unmodifiable(_rounds);
  bool get isSequence => activity is SequenceActivity;

  /// Steps in the correct order (sequence only).
  List<PictureCard> get sequenceSteps => [for (final r in _rounds) r.correct];

  Round _matchRound(MatchItem item, PromptMode mode) {
    final distractors = item.options.where((o) => o.id != item.correct).take(config.choicesShown - 1);
    final options = [item.correctOption, ...distractors]..shuffle(_random);
    return Round(correctId: item.correct, options: options, prompt: item.prompt, hint: item.hint, promptMode: mode);
  }

  /// Sequence: the "watch me first" model has been shown; the child's turn starts.
  void startPlaying() {
    if (_phase != RunPhase.watching) return;
    _phase = RunPhase.playing;
    notifyListeners();
  }

  /// Sequence: show the routine again, allowed until the first card is placed.
  bool watchAgain() {
    if (_phase != RunPhase.playing || placed.isNotEmpty) return false;
    _phase = RunPhase.watching;
    notifyListeners();
    return true;
  }

  List<Round> _sequenceRounds(SequenceItem item) {
    final steps = config.stepsFor(item);
    final cards = [...steps];
    // Never start already in order: that would be a free answer.
    for (var i = 0; i < 10 && _inOrder(cards, steps); i++) {
      cards.shuffle(_random);
    }
    if (_inOrder(cards, steps) && cards.length > 1) cards.add(cards.removeAt(0));
    sequenceCards = cards;
    // Every slot offers all cards not yet placed, in their fixed display positions.
    return [
      for (var i = 0; i < steps.length; i++)
        Round(
          correctId: steps[i].id,
          options: cards.where((c) => !steps.take(i).any((s) => s.id == c.id)).toList(),
          hint: MediaRef(text: steps[i].label, audio: steps[i].audio),
        ),
    ];
  }

  static bool _inOrder(List<PictureCard> a, List<PictureCard> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  TapResult tap(String optionId) {
    if (_phase != RunPhase.playing) return const Ignored();
    final r = round;
    if (r.removed.contains(optionId) || !r.options.any((o) => o.id == optionId)) return const Ignored();

    if (optionId == r.correctId) {
      if (r.wrongTries == 0) r.assistance = Assistance.independent;
      if (isSequence) placed.add(optionId);
      _phase = RunPhase.celebrating;
      notifyListeners();
      return Correct(lastRound: _index == _rounds.length - 1);
    }

    r.wrongTries++;
    r.lastWrongId = optionId;
    var help = ladder.afterWrong(r.wrongTries);
    if (help == HelpStep.fewerChoices) {
      final removable = r.visible.where((o) => o.id != r.correctId).toList();
      if (r.visible.length > 2 && removable.isNotEmpty) {
        // Remove the card just tapped if possible: it is the one causing confusion.
        final drop = removable.firstWhere((o) => o.id == optionId, orElse: () => removable.first);
        r.removed.add(drop.id);
      } else {
        help = HelpStep.hint;
      }
    }
    r.help = help;
    r.assistance = r.assistance.max(HelpLadder.assistanceFor(help));
    notifyListeners();
    return Wrong(help);
  }

  /// After the celebration: next round, or complete.
  void advance() {
    if (_phase != RunPhase.celebrating) return;
    if (_index < _rounds.length - 1) {
      _index++;
      _phase = RunPhase.playing;
    } else {
      _phase = RunPhase.complete;
      endedAt = _clock();
    }
    notifyListeners();
  }

  /// Child left (home button, app closed). No-op once complete.
  void abandon() {
    if (_phase == RunPhase.complete || _phase == RunPhase.abandoned) return;
    _phase = RunPhase.abandoned;
    endedAt = _clock();
    notifyListeners();
  }

  bool get finished => _phase == RunPhase.complete || _phase == RunPhase.abandoned;

  AttemptResult get result {
    assert(finished, 'result is only available once the run has finished');
    final touched = _rounds.where((r) => r.assistance != Assistance.none);
    return AttemptResult(
      outcome: _phase == RunPhase.complete ? 'completed' : 'not_completed',
      assistance: touched.fold(Assistance.none, (a, r) => a.max(r.assistance)),
      itemsTotal: _rounds.length,
      itemsIndependent: _rounds.where((r) => r.assistance == Assistance.independent).length,
      choicesReduced: _rounds.any((r) => r.removed.isNotEmpty),
      startedAt: startedAt,
      endedAt: endedAt!,
    );
  }
}
