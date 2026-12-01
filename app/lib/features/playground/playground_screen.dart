import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/content/content_repository.dart';
import '../../data/content/models.dart';
import '../../data/db/database.dart';
import '../../data/play_recorder.dart';
import '../../shared/ak_image.dart';
import '../../shared/effects.dart';
import '../../shared/guide.dart';
import '../../shared/scene_background.dart';
import '../../shared/squishy.dart';
import '../activity/engine/preferences.dart';
import 'playground_prefs.dart';

/// M2 test menu: launch each activity and flip the child's settings to see
/// them change the activity. Replaced by the child world + profiles in M3.
class PlaygroundScreen extends ConsumerWidget {
  const PlaygroundScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(contentProvider);
    return Scaffold(
      body: SceneBackground(
        scene: Scene.meadow,
        child: SafeArea(
          child: switch (content) {
            AsyncData(:final value) => _Body(bundle: value),
            AsyncError(:final error) => Center(child: Text('Could not load content:\n$error')),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.bundle});

  final ContentBundle bundle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(AkSizes.pagePadding),
      children: [
        Row(
          children: [
            const GuideBuddy(size: 92),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AbilityKids', style: text.displaySmall),
                  Text('Test playground', style: text.titleMedium!.copyWith(color: AkColors.inkSoft)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        for (final (i, a) in bundle.activities.indexed) ...[
          PopIn(delay: Duration(milliseconds: 90 * i), child: _ActivityCard(activity: a)),
          const SizedBox(height: 18),
        ],
        const SizedBox(height: 8),
        const _SettingsPanel(),
        const SizedBox(height: 18),
        _SavedPlay(bundle: bundle),
        const SizedBox(height: 24),
        Text(
          'Pictures: Fluent Emoji (Microsoft, MIT). Voice: generated placeholder, to be replaced by real recordings.',
          style: text.bodySmall!.copyWith(color: AkColors.inkSoft),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.activity});

  final ActivityDef activity;

  @override
  Widget build(BuildContext context) {
    final accent = switch (activity.environment) {
      Environment.animalVillage => AkColors.sunshine,
      Environment.dailyLifeTown => AkColors.sky,
      Environment.numberGarden => AkColors.leaf,
      Environment.talkBoard => AkColors.grape,
    };
    final image = activity.icon ?? switch (activity) {
      ChoiceBoardActivity(:final tiles) => tiles.first.image,
      MatchActivity(:final items) => items.first.correctOption.image,
      SequenceActivity(:final items) => items.first.steps.first.image,
    };
    final text = Theme.of(context).textTheme;
    return Squishy(
      key: ValueKey('activity-${activity.id}'),
      onTap: () => context.go('/play/${activity.id}'),
      semanticLabel: activity.title,
      color: Color.lerp(AkColors.card, accent, 0.22)!,
      borderColor: accent,
      borderWidth: 5,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 96,
            height: 96,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AkColors.card, borderRadius: BorderRadius.circular(24)),
            child: AkImage(image, label: activity.title),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(activity.title, style: text.headlineSmall),
                Text(
                  '${activity.environment.title} · ${_kind(activity)}',
                  style: text.titleSmall!.copyWith(color: AkColors.inkSoft),
                ),
              ],
            ),
          ),
          const Icon(Icons.play_circle_fill_rounded, size: 52, color: AkColors.ink),
        ],
      ),
    );
  }

  static String _kind(ActivityDef a) => switch (a) {
        MatchActivity() => 'match',
        SequenceActivity() => 'put in order',
        ChoiceBoardActivity() => 'talk board',
      };
}

/// The child's settings (docs/01 §6.1), for testing. Applied on the next launch.
class _SettingsPanel extends ConsumerWidget {
  const _SettingsPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(playgroundPrefsProvider);
    void set(ChildPrefs Function(ChildPrefs) f) => ref.read(playgroundPrefsProvider.notifier).update(f);
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AkColors.card.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AkSizes.radius),
        border: Border.all(color: const Color(0xFFEADBC8), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Child's settings", style: text.titleLarge),
          Text('For testing: change one, then start an activity.', style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
          const SizedBox(height: 8),
          _Choice('Difficulty', Difficulty.values, p.difficulty, (v) => set((p) => p.copyWith(difficulty: v)), (v) => v.json),
          _Choice<int?>('Choices', const [null, 2, 3, 4], p.choiceCount, (v) => set((p) => p.copyWith(choiceCount: () => v)),
              (v) => v?.toString() ?? 'auto'),
          _Choice('Instructions', Channel.values, p.instructions, (v) => set((p) => p.copyWith(instructions: v)), (v) => v.json),
          _Choice('Feedback', Channel.values, p.feedback, (v) => set((p) => p.copyWith(feedback: v)), (v) => v.json),
          _Choice('Sounds', SoundLevel.values, p.soundEffects, (v) => set((p) => p.copyWith(soundEffects: v)), (v) => v.json),
          _Choice('Animations', MotionLevel.values, p.animations, (v) => set((p) => p.copyWith(animations: v)), (v) => v.json),
          _Choice('Interaction', Interaction.values, p.interaction, (v) => set((p) => p.copyWith(interaction: v)), (v) => v.json),
          _Choice('Auto-adapt', const [true, false], p.autoAdapt, (v) => set((p) => p.copyWith(autoAdapt: v)), (v) => v ? 'on' : 'off'),
        ],
      ),
    );
  }
}

class _Choice<T> extends StatelessWidget {
  const _Choice(this.label, this.values, this.selected, this.onChanged, this.name);

  final String label;
  final List<T> values;
  final T selected;
  final ValueChanged<T> onChanged;
  final String Function(T) name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final v in values)
                ChoiceChip(
                  key: ValueKey('pref-$label-${name(v)}'),
                  label: Text(name(v)),
                  selected: v == selected,
                  onSelected: (_) => onChanged(v),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Proves play is saved on the device: the latest attempt rows from SQLite.
class _SavedPlay extends ConsumerWidget {
  const _SavedPlay({required this.bundle});

  final ContentBundle bundle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final rows = ref.watch(recentAttemptsProvider).value ?? const <AttemptRow>[];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AkColors.card.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(AkSizes.radius),
        border: Border.all(color: const Color(0xFFEADBC8), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Saved on this phone', style: text.titleLarge),
          if (rows.isEmpty)
            Text('Nothing yet. Play an activity.', style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
          for (final r in rows)
            Padding(
              key: ValueKey('attempt-${r.id}'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${bundle.byId(r.activityId)?.title ?? r.activityId}: ${r.outcome.replaceAll('_', ' ')}, '
                '${r.itemsIndependent}/${r.itemsTotal} on their own, help: ${r.assistance}'
                '${r.choicesReduced ? ', fewer choices' : ''}',
                style: text.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}
