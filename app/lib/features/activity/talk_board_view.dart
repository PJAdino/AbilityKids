import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/theme.dart';
import '../../data/content/content_repository.dart';
import '../../data/content/models.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/guide.dart';
import '../../shared/scene_background.dart';
import '../../shared/squishy.dart';
import '../child/child_screens.dart';
import 'engine/presentation.dart';

/// Choice board (docs/01 §6.4): tap a picture and it grows and speaks its phrase.
/// No right answer, no score, nothing recorded (design D4).
class TalkBoardScreen extends ConsumerStatefulWidget {
  const TalkBoardScreen({super.key, required this.childId, required this.activity, required this.config, required this.bundle});

  final String childId;

  final ChoiceBoardActivity activity;
  final PresentationConfig config;
  final ContentBundle bundle;

  @override
  ConsumerState<TalkBoardScreen> createState() => _TalkBoardScreenState();
}

class _TalkBoardScreenState extends ConsumerState<TalkBoardScreen> {
  late final AppAudio _audio;
  BoardTile? _speaking;
  int _cheer = 0;
  Timer? _close;

  @override
  void initState() {
    super.initState();
    _audio = ref.read(audioProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.config.instructions.hasAudio) _audio.voice(_prompt?.audio);
    });
  }

  MediaRef? get _prompt => widget.bundle.voice['talk_prompt']?.first;

  @override
  void dispose() {
    _close?.cancel();
    _audio.stop();
    super.dispose();
  }

  void _say(BoardTile tile) {
    _audio.sfx(Sfx.pop, volume: widget.config.soundVolume);
    _audio.voice(tile.audio);
    _close?.cancel();
    _close = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _speaking = null);
    });
    setState(() {
      _speaking = tile;
      _cheer++;
    });
  }

  void _home() {
    _audio.sfx(Sfx.tap, volume: widget.config.soundVolume);
    context.go(ChildRoutes.world(widget.childId));
  }

  @override
  Widget build(BuildContext context) {
    // choice_count limits how many tiles show (default: all).
    final tiles = widget.activity.tiles.take(widget.config.choicesFromPrefs ?? widget.activity.tiles.length).toList();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _speaking != null ? setState(() => _speaking = null) : _home();
      },
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.talk,
          child: Stack(
            children: [
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AkSizes.pagePadding, 8, AkSizes.pagePadding, 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 88,
                            child: Squishy(
                              key: const ValueKey('home-button'),
                              onTap: _home,
                              semanticLabel: 'Home',
                              borderColor: AkColors.coral,
                              borderWidth: 4,
                              radius: 26,
                              padding: const EdgeInsets.all(12),
                              child: Image.asset('assets/ui/house.png', height: 52),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: AkSizes.pagePadding),
                      child: Row(
                        children: [
                          GuideBuddy(cheer: _cheer, onTap: () => _audio.voice(_prompt?.audio)),
                          const SizedBox(width: 6),
                          Flexible(
                            child: SpeechBubble(
                              text: _prompt?.text ?? 'Talk',
                              visible: widget.config.instructions.hasVisual,
                              onReplay: () => _audio.voice(_prompt?.audio),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final cols = box.maxWidth > 600 ? 3 : 2;
                          const gap = AkSizes.targetGap;
                          final size = min((box.maxWidth - AkSizes.pagePadding * 2 - gap * (cols - 1)) / cols, 220.0);
                          return SingleChildScrollView(
                            padding: const EdgeInsets.all(AkSizes.pagePadding),
                            child: Wrap(
                              alignment: WrapAlignment.center,
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                for (final (i, t) in tiles.indexed)
                                  PopIn(
                                    delay: Duration(milliseconds: 70 * i),
                                    child: _BoardTileView(
                                      key: ValueKey('tile-${t.id}'),
                                      tile: t,
                                      size: size,
                                      onTap: () => _say(t),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (_speaking != null)
                Positioned.fill(
                  child: GestureDetector(
                    key: const ValueKey('speaking-overlay'),
                    onTap: () => setState(() => _speaking = null),
                    child: ColoredBox(
                      color: AkColors.ink.withValues(alpha: 0.3),
                      child: Center(child: PopIn(key: ValueKey(_speaking!.id), child: _BigTile(tile: _speaking!))),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardTileView extends StatelessWidget {
  const _BoardTileView({super.key, required this.tile, required this.size, required this.onTap});

  final BoardTile tile;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AkColors.accentFor(tile.id);
    return Transform.rotate(
      angle: wobbleFor(tile.id),
      child: SizedBox(
        width: size,
        child: Squishy(
          onTap: onTap,
          semanticLabel: tile.phrase,
          color: Color.lerp(AkColors.card, accent, 0.18)!,
          borderColor: accent,
          borderWidth: 5,
          padding: EdgeInsets.all(size * 0.08),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AkImage(tile.image, label: tile.label, size: size * 0.6),
              Text(tile.label, style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chosen tile, big, with its phrase: something a child can show a grown-up.
class _BigTile extends StatelessWidget {
  const _BigTile({required this.tile});

  final BoardTile tile;

  @override
  Widget build(BuildContext context) {
    final accent = AkColors.accentFor(tile.id);
    return Container(
      margin: const EdgeInsets.all(32),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AkColors.card,
        borderRadius: BorderRadius.circular(44),
        border: Border.all(color: accent, width: 8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AkImage(tile.image, label: tile.label, size: 220),
          const SizedBox(height: 8),
          Text(tile.phrase, textAlign: TextAlign.center, style: Theme.of(context).textTheme.displaySmall),
        ],
      ),
    );
  }
}
