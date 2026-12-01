import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audio.dart';
import '../../core/theme.dart';
import '../../data/children_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/content/models.dart';
import '../../data/db/database.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/guide.dart';
import '../../shared/scene_background.dart';
import '../../shared/squishy.dart';
import 'parental_gate.dart';
import 'play_time.dart';

/// Child-mode routes, in one place.
abstract final class ChildRoutes {
  static String world(String c) => '/child/$c';
  static String env(String c, Environment e) => '/child/$c/env/${e.json}';
  static String play(String c, String activityId) => '/child/$c/play/$activityId';
  static String stickers(String c) => '/child/$c/stickers';
  static String rest(String c) => '/child/$c/break';
}

/// The small grown-ups button (top right): deliberately small and quiet, so it
/// isn't a child's target. Opens the parental gate, then the parent area.
class GrownUpsButton extends StatelessWidget {
  const GrownUpsButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Grown-ups',
      child: GestureDetector(
        key: const ValueKey('grown-ups'),
        onTap: () async {
          if (await showParentalGate(context) && context.mounted) context.go('/parent');
        },
        child: Container(
          width: 52,
          height: 52,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: AkColors.card.withValues(alpha: 0.75), shape: BoxShape.circle),
          child: Opacity(opacity: 0.8, child: Image.asset('assets/ui/gear.png')),
        ),
      ),
    );
  }
}

/// Child mode never exits by the system back button (design §3.4).
class _ChildPop extends StatelessWidget {
  const _ChildPop({required this.child, this.onBack});

  final Widget child;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) onBack?.call();
        },
        child: child,
      );
}

// ---------------------------------------------------------------------------

/// "Who's playing?": big avatar tiles. Skipped when there is one child.
class WhoIsPlayingScreen extends ConsumerWidget {
  const WhoIsPlayingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = ref.watch(childrenProvider).value;
    if (children == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (children.length == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) _enter(context, ref, children.single.id);
      });
    }
    final text = Theme.of(context).textTheme;
    return _ChildPop(
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.meadow,
          child: SafeArea(
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(AkSizes.pagePadding, 8, AkSizes.pagePadding, 0),
                  child: Row(children: [Spacer(), GrownUpsButton()]),
                ),
                const GuideBuddy(size: 110),
                const SizedBox(height: 8),
                Text(children.isEmpty ? 'Ask a grown-up to add you!' : "Who's playing?", style: text.displaySmall),
                const SizedBox(height: 24),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(AkSizes.pagePadding),
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: AkSizes.targetGap,
                      runSpacing: AkSizes.targetGap,
                      children: [
                        for (final (i, c) in children.indexed)
                          PopIn(
                            delay: Duration(milliseconds: 80 * i),
                            child: _AvatarTile(child: c, onTap: () => _enter(context, ref, c.id)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void _enter(BuildContext context, WidgetRef ref, String childId) {
    ref.read(playTimeProvider.notifier).restart();
    context.go(ChildRoutes.world(childId));
  }
}

class _AvatarTile extends StatelessWidget {
  const _AvatarTile({required this.child, required this.onTap});

  final ChildRow child;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = AkColors.accentFor(child.avatarId);
    return SizedBox(
      width: 150,
      child: Squishy(
        key: ValueKey('child-${child.id}'),
        onTap: onTap,
        semanticLabel: child.nickname,
        color: Color.lerp(AkColors.card, accent, 0.2)!,
        borderColor: accent,
        borderWidth: 5,
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(avatarAsset(child.avatarId), width: 96, height: 96),
            Text(child.nickname, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// The child's world: big buttons for each place, the sticker book and the talk board.
class WorldScreen extends ConsumerWidget {
  const WorldScreen({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final child = ref.watch(childProvider(childId)).value;
    final bundle = ref.watch(contentProvider).value;
    final rewards = ref.watch(rewardsProvider(childId)).value;
    if (child == null || bundle == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final places = [
      for (final e in [Environment.animalVillage, Environment.dailyLifeTown, Environment.numberGarden])
        if (bundle.inEnvironment(e).isNotEmpty) e,
    ];
    final talk = bundle.inEnvironment(Environment.talkBoard).firstOrNull;
    void sfx() => ref.read(audioProvider).sfx(Sfx.tap);
    return _ChildPop(
      onBack: () => context.go('/'),
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.savanna,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(AkSizes.pagePadding),
              children: [
                Row(
                  children: [
                    GestureDetector(
                      key: const ValueKey('switch-child'),
                      onTap: () => context.go('/'),
                      child: Row(
                        children: [
                          Container(
                            width: 76,
                            height: 76,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AkColors.card,
                              shape: BoxShape.circle,
                              border: Border.all(color: AkColors.accentFor(child.avatarId), width: 4),
                            ),
                            child: Image.asset(avatarAsset(child.avatarId)),
                          ),
                          const SizedBox(width: 10),
                          Text(child.nickname, style: Theme.of(context).textTheme.headlineMedium),
                        ],
                      ),
                    ),
                    const Spacer(),
                    _StarCount(stars: rewards?.stars ?? 0),
                    const SizedBox(width: 8),
                    const GrownUpsButton(),
                  ],
                ),
                const SizedBox(height: 20),
                for (final (i, e) in places.indexed) ...[
                  PopIn(
                    delay: Duration(milliseconds: 80 * i),
                    child: _PlaceButton(
                      key: ValueKey('place-${e.json}'),
                      title: e.title,
                      image: _placeImage(e, bundle),
                      color: _placeColor(e),
                      onTap: () {
                        sfx();
                        context.go(ChildRoutes.env(childId, e));
                      },
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _PlaceButton(
                        key: const ValueKey('place-stickers'),
                        title: 'Stickers',
                        image: 'assets/ui/sticker_book.png',
                        color: AkColors.coral,
                        compact: true,
                        onTap: () {
                          sfx();
                          context.go(ChildRoutes.stickers(childId));
                        },
                      ),
                    ),
                    if (talk != null) ...[
                      const SizedBox(width: 16),
                      Expanded(
                        child: _PlaceButton(
                          key: const ValueKey('place-talk'),
                          title: 'Talk',
                          image: ContentRepository.media(talk.icon ?? 'images/talk/talk.png'),
                          color: AkColors.grape,
                          compact: true,
                          onTap: () {
                            sfx();
                            context.go(ChildRoutes.play(childId, talk.id));
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _placeImage(Environment e, ContentBundle b) => switch (e) {
        Environment.animalVillage => ContentRepository.media('images/animals/lion.png'),
        Environment.dailyLifeTown => 'assets/ui/hut.png',
        Environment.numberGarden => 'assets/ui/seedling.png',
        Environment.talkBoard => 'assets/ui/speaker.png',
      };

  static Color _placeColor(Environment e) => switch (e) {
        Environment.animalVillage => AkColors.sunshine,
        Environment.dailyLifeTown => AkColors.sky,
        Environment.numberGarden => AkColors.leaf,
        Environment.talkBoard => AkColors.grape,
      };
}

class _StarCount extends StatelessWidget {
  const _StarCount({required this.stars});

  final int stars;

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('star-count'),
        padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
        decoration: BoxDecoration(color: AkColors.card.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(30)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/ui/star.png', width: 34, height: 34),
            const SizedBox(width: 4),
            Text('$stars', style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      );
}

class _PlaceButton extends StatelessWidget {
  const _PlaceButton({
    super.key,
    required this.title,
    required this.image,
    required this.color,
    required this.onTap,
    this.compact = false,
  });

  final String title;
  final String image;
  final Color color;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final pic = Image.asset(image, width: compact ? 72 : 110, height: compact ? 72 : 110);
    return Squishy(
      onTap: onTap,
      semanticLabel: title,
      color: Color.lerp(AkColors.card, color, 0.3)!,
      borderColor: color,
      borderWidth: 5,
      padding: EdgeInsets.all(compact ? 12 : 16),
      child: compact
          ? Column(children: [pic, Text(title, style: Theme.of(context).textTheme.titleLarge)])
          : Row(
              children: [
                pic,
                const SizedBox(width: 16),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineMedium)),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------

/// One place in the world: its activities as big picture tiles.
class EnvironmentScreen extends ConsumerWidget {
  const EnvironmentScreen({super.key, required this.childId, required this.environment});

  final String childId;
  final Environment environment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundle = ref.watch(contentProvider).value;
    final rewards = ref.watch(rewardsProvider(childId)).value;
    if (bundle == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final activities = bundle.inEnvironment(environment);
    void back() => context.go(ChildRoutes.world(childId));
    return _ChildPop(
      onBack: back,
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.forEnvironment(environment),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(AkSizes.pagePadding, 8, AkSizes.pagePadding, 0),
                  child: Row(
                    children: [
                      _HomeButton(onTap: () {
                        ref.read(audioProvider).sfx(Sfx.tap);
                        back();
                      }),
                      const SizedBox(width: 16),
                      Expanded(child: Text(environment.title, style: Theme.of(context).textTheme.headlineMedium)),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final size = ((box.maxWidth - AkSizes.pagePadding * 2 - AkSizes.targetGap) / 2).clamp(120.0, 220.0);
                      return SingleChildScrollView(
                        padding: const EdgeInsets.all(AkSizes.pagePadding),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          spacing: AkSizes.targetGap,
                          runSpacing: AkSizes.targetGap,
                          children: [
                            for (final (i, a) in activities.indexed)
                              PopIn(
                                delay: Duration(milliseconds: 80 * i),
                                child: _ActivityTile(
                                  activity: a,
                                  size: size,
                                  done: rewards?.completedActivities.contains(a.id) ?? false,
                                  onTap: () {
                                    ref.read(audioProvider).sfx(Sfx.tap);
                                    context.go(ChildRoutes.play(childId, a.id));
                                  },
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
        ),
      ),
    );
  }
}

class _HomeButton extends StatelessWidget {
  const _HomeButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 88,
        child: Squishy(
          key: const ValueKey('home-button'),
          onTap: onTap,
          semanticLabel: 'Home',
          borderColor: AkColors.coral,
          borderWidth: 4,
          radius: 26,
          padding: const EdgeInsets.all(12),
          child: Image.asset('assets/ui/house.png', height: 52),
        ),
      );
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.activity, required this.size, required this.done, required this.onTap});

  final ActivityDef activity;
  final double size;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = activity.icon ?? switch (activity) {
      MatchActivity(:final items) => items.first.correctOption.image,
      SequenceActivity(:final items) => items.first.steps.first.image,
      ChoiceBoardActivity(:final tiles) => tiles.first.image,
    };
    final accent = AkColors.accentFor(activity.id);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Transform.rotate(
          angle: wobbleFor(activity.id),
          child: SizedBox(
            width: size,
            child: Squishy(
              key: ValueKey('activity-${activity.id}'),
              onTap: onTap,
              semanticLabel: activity.title,
              borderColor: accent,
              borderWidth: 5,
              padding: EdgeInsets.all(size * 0.08),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AkImage(image, label: activity.title, size: size * 0.6),
                  Text(activity.title,
                      textAlign: TextAlign.center, maxLines: 2, style: Theme.of(context).textTheme.titleMedium),
                ],
              ),
            ),
          ),
        ),
        if (done) Positioned(right: -6, top: -6, child: Image.asset('assets/ui/star.png', width: 44, height: 44)),
      ],
    );
  }
}

// ---------------------------------------------------------------------------

/// Earned stickers in colour; the rest as soft silhouettes to look forward to.
class StickerBookScreen extends ConsumerWidget {
  const StickerBookScreen({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundle = ref.watch(contentProvider).value;
    final rewards = ref.watch(rewardsProvider(childId)).value;
    if (bundle == null || rewards == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    void back() => context.go(ChildRoutes.world(childId));
    final text = Theme.of(context).textTheme;
    return _ChildPop(
      onBack: back,
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.talk,
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(AkSizes.pagePadding),
              children: [
                Row(
                  children: [
                    _HomeButton(onTap: back),
                    const SizedBox(width: 16),
                    Expanded(child: Text('My stickers', style: text.headlineMedium)),
                    _StarCount(stars: rewards.stars),
                  ],
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: AkSizes.targetGap,
                  runSpacing: AkSizes.targetGap,
                  children: [
                    for (final s in bundle.stickers.values)
                      _StickerSlot(sticker: s, earned: rewards.stickers.contains(s.id)),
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

class _StickerSlot extends StatelessWidget {
  const _StickerSlot({required this.sticker, required this.earned});

  final Sticker sticker;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final img = AkImage(sticker.image, label: sticker.label, size: 110);
    return Container(
      key: ValueKey('sticker-${sticker.id}-${earned ? 'earned' : 'locked'}'),
      width: 150,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AkColors.card,
        borderRadius: BorderRadius.circular(AkSizes.radius),
        border: Border.all(color: earned ? AkColors.sunshine : const Color(0xFFE6DDF5), width: 4),
      ),
      child: Column(
        children: [
          earned
              ? img
              // Silhouette: something to look forward to, never a "missing" mark.
              : ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x33604F8C), BlendMode.srcIn), child: img),
          Text(earned ? sticker.label : '?', style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// "All done for now": a calm stopping point after 5 activities or 15 minutes,
/// with an idea for the grown-up to try offline. Carrying on needs a grown-up.
class BreakScreen extends ConsumerWidget {
  const BreakScreen({super.key, required this.childId});

  final String childId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bundle = ref.watch(contentProvider).value;
    final rewards = ref.watch(rewardsProvider(childId)).value;
    final text = Theme.of(context).textTheme;
    final idea = bundle == null
        ? null
        : [
            for (final id in rewards?.completedActivities ?? const <String>{})
              if (bundle.byId(id)?.suggestionId case final s?) bundle.suggestions[s],
          ].nonNulls.firstOrNull;
    return _ChildPop(
      child: Scaffold(
        body: SceneBackground(
          scene: Scene.talk,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(32),
                child: Column(
                  children: [
                    PopIn(child: Image.asset('assets/ui/moon.png', width: 140, height: 140)),
                    const GuideBuddy(size: 100),
                    const SizedBox(height: 12),
                    Text('Great playing!', style: text.displaySmall, textAlign: TextAlign.center),
                    Text('Time for a break.', style: text.headlineSmall, textAlign: TextAlign.center),
                    if (idea != null) ...[
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AkColors.card,
                          borderRadius: BorderRadius.circular(AkSizes.radius),
                          border: Border.all(color: const Color(0xFFEADBC8), width: 2),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('For grown-ups: try this together', style: text.titleMedium),
                            const SizedBox(height: 4),
                            Text(idea, style: text.bodyLarge),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    OutlinedButton.icon(
                      key: const ValueKey('keep-playing'),
                      icon: Image.asset('assets/ui/locked.png', width: 22),
                      label: const Text('Grown-ups: keep playing'),
                      onPressed: () async {
                        if (await showParentalGate(context) && context.mounted) {
                          ref.read(playTimeProvider.notifier).restart();
                          context.go(ChildRoutes.world(childId));
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
