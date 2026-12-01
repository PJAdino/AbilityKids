import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/theme.dart';
import '../../data/content/content_repository.dart';
import '../../data/children_repository.dart';
import '../../data/content/models.dart';
import '../../data/play_recorder.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/guide.dart';
import '../../shared/motion.dart';
import '../../shared/scene_background.dart';
import '../../shared/squishy.dart';
import '../child/child_screens.dart';
import '../child/play_time.dart';
import 'engine/activity_run.dart';
import 'engine/ladder.dart';
import 'engine/presentation.dart';
import 'match_view.dart';
import 'sequence_view.dart';
import 'talk_board_view.dart';

/// Plays one activity. Match and sequence run through [ActivityRun] (scored,
/// with the help ladder); the talk board is free play (not scored, not recorded).
class ActivityScreen extends ConsumerWidget {
  const ActivityScreen({super.key, required this.childId, required this.activityId});

  final String childId;
  final String activityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundle = ref.watch(contentProvider).value;
    final activity = bundle?.byId(activityId);
    // The child's own settings (from their profile), read once per activity.
    final prefs = ref.watch(prefsProvider(childId)).value;
    if (bundle == null || activity == null || prefs == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final config = PresentationConfig.from(prefs, systemReduceMotion: MediaQuery.disableAnimationsOf(context));
    return MotionScope(
      level: config.motion,
      child: switch (activity) {
        ChoiceBoardActivity() =>
          TalkBoardScreen(childId: childId, activity: activity, config: config, bundle: bundle),
        _ => _ScoredActivity(childId: childId, activity: activity, config: config, bundle: bundle),
      },
    );
  }
}

class _ScoredActivity extends ConsumerStatefulWidget {
  const _ScoredActivity({required this.childId, required this.activity, required this.config, required this.bundle});

  final String childId;
  final ActivityDef activity;
  final PresentationConfig config;
  final ContentBundle bundle;

  @override
  ConsumerState<_ScoredActivity> createState() => _ScoredActivityState();
}

class _ScoredActivityState extends ConsumerState<_ScoredActivity> {
  late ActivityRun _run;
  // Read up front: `ref` can't be used in dispose(), where an early exit is saved.
  late final AppAudio _audio;
  late final PlayRecorder _recorder;
  late final RewardsRepository _rewards;
  late final PlayTimeTracker _playTime;

  /// Set when this run earned the activity's sticker for the first time.
  Sticker? _newSticker;
  bool _counted = false;

  /// What Tembo is saying right now.
  String _line = '';
  int _cheer = 0;
  int _confetti = 0;
  final Map<String, int> _shakes = {};
  bool _saved = false;
  int _speech = 0;
  Timer? _advanceTimer;

  /// Sequence "watch me first": index of the step being shown, null when not showing.
  int? _demoStep;
  int _demoToken = 0;

  PresentationConfig get _cfg => widget.config;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioProvider);
    _recorder = ref.read(playRecorderProvider);
    _rewards = ref.read(rewardsRepositoryProvider);
    _playTime = ref.read(playTimeProvider.notifier);
    _start();
  }

  void _start() {
    _run = ActivityRun(widget.activity, _cfg)..addListener(_onRunChanged);
    _saved = false;
    _counted = false;
    _newSticker = null;
    _shakes.clear();
    _line = widget.activity.instruction?.text ?? widget.activity.title;
    _demoStep = null;
    // Let the first frame settle, then speak (sequences show the routine first).
    WidgetsBinding.instance.addPostFrameCallback((_) => _run.isSequence ? _playDemo() : _introduceRound(first: true));
  }

  static const _demoStepTime = Duration(milliseconds: 2100);

  /// Show the routine in order, step by step with its words, then hand over:
  /// children learn the order before they're asked to rebuild it.
  Future<void> _playDemo() async {
    if (!mounted) return;
    final token = ++_demoToken;
    bool live() => mounted && token == _demoToken;
    final watch = _voiceLine('watch_first');
    setState(() {
      _demoStep = -1;
      _line = watch?.text ?? '';
    });
    if (_cfg.instructions.hasAudio) _say([watch?.audio]);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    final steps = _run.sequenceSteps;
    for (var i = 0; i < steps.length; i++) {
      if (!live()) return;
      _sfx(Sfx.place);
      setState(() {
        _demoStep = i;
        _line = steps[i].label;
      });
      if (_cfg.instructions.hasAudio) _say([steps[i].audio]);
      await Future<void>.delayed(_demoStepTime);
    }
    if (!live()) return;
    final turn = _voiceLine('your_turn');
    setState(() {
      _demoStep = null;
      _line = turn?.text ?? (widget.activity.instruction?.text ?? '');
    });
    if (_cfg.instructions.hasAudio) _say([turn?.audio]);
    _run.startPlaying();
  }

  void _onRunChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _advanceTimer?.cancel();
    _speech++;
    _demoToken++;
    _audio.stop();
    // Stop listening first: abandoning notifies, and this screen can't rebuild any more.
    _run.removeListener(_onRunChanged);
    // Leaving mid-activity (system back, app killed in the background) still records an attempt.
    if (!_run.finished) {
      _run.abandon();
      _save();
    }
    _run.dispose();
    super.dispose();
  }

  // ---- audio ---------------------------------------------------------------

  /// Speak clips one after another; a newer call cancels the rest of an older one.
  Future<void> _say(List<String?> clips) async {
    final id = ++_speech;
    for (final clip in clips) {
      if (id != _speech || !mounted) return;
      await _audio.voice(clip);
    }
  }

  void _sfx(Sfx s) => _audio.sfx(s, volume: _cfg.soundVolume);

  MediaRef? _voiceLine(String kind) => pickOne(widget.bundle.voice[kind]);

  void _introduceRound({bool first = false}) {
    if (!mounted) return;
    final instruction = widget.activity.instruction;
    final prompt = _run.round.prompt;
    setState(() => _line = instruction?.text ?? widget.activity.title);
    if (!_cfg.instructions.hasAudio) return;
    _say([if (first || _run.isSequence) instruction?.audio, if (!_run.isSequence) prompt?.audio]);
  }

  void _replay() {
    _sfx(Sfx.tap);
    if (_run.phase == RunPhase.watching) return;
    // Sequence: show the routine again, until the first card is placed.
    if (_run.isSequence && _run.watchAgain()) {
      _playDemo();
      return;
    }
    final r = _run.round;
    if (r.hinting) {
      _say([r.hint?.audio]);
    } else {
      _say([widget.activity.instruction?.audio, if (!_run.isSequence) r.prompt?.audio]);
    }
  }

  // ---- play ----------------------------------------------------------------

  void _onTap(String optionId) {
    final result = _run.tap(optionId);
    switch (result) {
      case Ignored():
        return;
      case Correct(:final lastRound):
        _sfx(lastRound ? Sfx.celebrate : (_run.isSequence ? Sfx.place : Sfx.correct));
        final praise = _voiceLine(lastRound ? 'complete' : 'praise');
        setState(() {
          _cheer++;
          if (_cfg.feedback.hasVisual) {
            _line = praise?.text ?? _line;
            if (lastRound) _confetti++;
          }
        });
        if (_cfg.feedback.hasAudio && (lastRound || !_run.isSequence)) _say([praise?.audio]);
        _advanceTimer?.cancel();
        _advanceTimer = Timer(
          Duration(milliseconds: lastRound ? 900 : (_run.isSequence ? 450 : 1400)),
          () {
            if (!mounted) return;
            _run.advance();
            if (_run.phase == RunPhase.complete) {
              _save();
            } else if (_run.isSequence) {
              setState(() => _line = widget.activity.instruction?.text ?? '');
            } else {
              _introduceRound();
            }
          },
        );
      case Wrong(:final help):
        _sfx(Sfx.gentle);
        final r = _run.round;
        final line = switch (help) {
          HelpStep.retry => _voiceLine('try_again'),
          HelpStep.hint || HelpStep.fewerChoices => r.hint,
          HelpStep.demonstrate => _voiceLine('demonstrate'),
        };
        setState(() {
          _shakes[optionId] = (_shakes[optionId] ?? 0) + 1;
          if (line != null) _line = line.text;
        });
        if (_cfg.feedback.hasAudio) _say([line?.audio]);
    }
  }

  Future<void> _save() async {
    if (_saved) return;
    _saved = true;
    _countPlay(deferred: true);
    try {
      final sticker = widget.activity.stickerId;
      final firstTime = _run.phase == RunPhase.complete &&
          sticker != null &&
          !await _rewards.hasCompleted(widget.childId, widget.activity.id);
      await _recorder.record(_run, childId: widget.childId);
      if (firstTime && mounted) setState(() => _newSticker = widget.bundle.stickers[sticker]);
    } catch (e) {
      debugPrint('Could not save attempt: $e');
    }
  }

  /// Counts this run towards the "time for a break" stopping point, once.
  /// Deferred when it may run while the screen is torn down (providers can't
  /// change then); immediate from a tap, so the break check below sees it.
  void _countPlay({bool deferred = false}) {
    if (_counted) return;
    _counted = true;
    deferred ? Future.microtask(_playTime.activityPlayed) : _playTime.activityPlayed();
  }

  void _home() {
    _sfx(Sfx.tap);
    _countPlay();
    if (!_run.finished) {
      _run.abandon();
      _save();
    }
    context.go(_playTime.shouldStop
        ? ChildRoutes.rest(widget.childId)
        : ChildRoutes.env(widget.childId, widget.activity.environment));
  }

  void _again() {
    _sfx(Sfx.tap);
    _run.removeListener(_onRunChanged);
    _run.dispose();
    setState(_start);
  }

  @override
  Widget build(BuildContext context) {
    final complete = _run.phase == RunPhase.complete;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home();
      },
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.forEnvironment(widget.activity.environment),
          child: Stack(
            children: [
              SafeArea(
                child: Column(
                  children: [
                    _TopBar(onHome: _home, done: _run.roundIndex + (_run.phase == RunPhase.celebrating || _run.phase == RunPhase.complete ? 1 : 0), total: _run.roundCount),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AkSizes.pagePadding),
                      child: Row(
                        children: [
                          GuideBuddy(cheer: _cheer, onTap: _replay),
                          const SizedBox(width: 6),
                          Flexible(
                            child: SpeechBubble(
                              text: _line,
                              visible: _cfg.instructions.hasVisual || _run.round.hinting,
                              onReplay: _replay,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(AkSizes.pagePadding),
                        child: _run.isSequence
                            ? SequenceView(run: _run, shakes: _shakes, onTap: _onTap, config: _cfg, demoStep: _demoStep)
                            : MatchView(run: _run, shakes: _shakes, onTap: _onTap, onPromptTap: _replay),
                      ),
                    ),
                  ],
                ),
              ),
              if (_confetti > 0) Positioned.fill(child: Confetti(key: ValueKey(_confetti))),
              if (complete) Positioned.fill(child: _FinishPanel(onAgain: _again, onHome: _home, sticker: _newSticker)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Home button (left) and one star per round (right). No text needed.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.onHome, required this.done, required this.total});

  final VoidCallback onHome;
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AkSizes.pagePadding, 8, AkSizes.pagePadding, 4),
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: Squishy(
              key: const ValueKey('home-button'),
              onTap: onHome,
              semanticLabel: 'Home',
              color: AkColors.card,
              borderColor: AkColors.coral,
              borderWidth: 4,
              radius: 26,
              padding: const EdgeInsets.all(12),
              child: Image.asset('assets/ui/house.png', height: 52),
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: AkColors.card.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(30)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < total; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: i < done ? 1 : 0.22,
                      child: AnimatedScale(
                        duration: MotionScope.duration(context, const Duration(milliseconds: 400)),
                        curve: Curves.elasticOut,
                        scale: i < done ? 1 : 0.8,
                        child: Image.asset('assets/ui/star.png', width: 34, height: 34),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// End of the activity: a big star, then "again" or "home". Pictures, not words.
class _FinishPanel extends StatelessWidget {
  const _FinishPanel({required this.onAgain, required this.onHome, this.sticker});

  final VoidCallback onAgain;
  final VoidCallback onHome;

  /// A sticker earned for the first time in this run, shown with a pop.
  final Sticker? sticker;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AkColors.ink.withValues(alpha: 0.35),
      child: Center(
        child: PopIn(
          child: Container(
            margin: const EdgeInsets.all(32),
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
            decoration: BoxDecoration(
              color: AkColors.card,
              borderRadius: BorderRadius.circular(40),
              border: Border.all(color: AkColors.sunshine, width: 6),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset('assets/ui/glowing_star.png', width: 150, height: 150),
                Text('All done!', style: Theme.of(context).textTheme.displaySmall),
                if (sticker != null) ...[
                  const SizedBox(height: 8),
                  PopIn(
                    key: const ValueKey('new-sticker'),
                    delay: const Duration(milliseconds: 400),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AkImage(sticker!.image, label: sticker!.label, size: 88),
                        Text('New sticker!', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _RoundButton(
                      key: const ValueKey('again-button'),
                      label: 'Play again',
                      color: AkColors.leaf,
                      onTap: onAgain,
                      child: const Icon(Icons.replay_rounded, size: 56, color: Colors.white),
                    ),
                    const SizedBox(width: AkSizes.targetGap),
                    _RoundButton(
                      key: const ValueKey('finish-home-button'),
                      label: 'Home',
                      color: AkColors.coral,
                      onTap: onHome,
                      child: Image.asset('assets/ui/house.png', width: 60),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({super.key, required this.label, required this.color, required this.onTap, required this.child});

  final String label;
  final Color color;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 110,
      height: 104,
      child: Squishy(onTap: onTap, semanticLabel: label, color: color, radius: 32, child: Center(child: child)),
    );
  }
}
