import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/content/content_repository.dart';
import '../../data/content/models.dart';
import '../../shared/ak_image.dart';

/// M1 placeholder home: proves bundled content loads on a device.
/// Replaced by the child world + parent area in M3.
class ContentCheckScreen extends ConsumerWidget {
  const ContentCheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = ref.watch(contentProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('AbilityKids · content check')),
      body: switch (content) {
        AsyncData(:final value) => _ActivityList(bundle: value),
        AsyncError(:final error) => Center(child: Text('Could not load content:\n$error')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ActivityList extends StatelessWidget {
  const _ActivityList({required this.bundle});

  final ContentBundle bundle;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AkSizes.pagePadding),
      children: [
        Text('${bundle.activities.length} activities bundled', style: Theme.of(context).textTheme.titleMedium),
        for (final env in Environment.values) ...[
          if (bundle.inEnvironment(env).isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(env.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            for (final a in bundle.inEnvironment(env))
              Card(
                child: ListTile(
                  key: ValueKey('activity-${a.id}'),
                  minTileHeight: 72,
                  leading: AkImage(a.icon ?? _firstImage(a), label: a.title, size: 48),
                  title: Text(a.title),
                  subtitle: Text('${a.type.json} · ${_size(a)} · ${a.skillArea.title}'),
                  onTap: () => context.go('/activity/${a.id}'),
                ),
              ),
          ],
        ],
      ],
    );
  }

  static String _size(ActivityDef a) => switch (a) {
        SequenceActivity(:final items) => _plural(items.first.steps.length, 'step'),
        ChoiceBoardActivity(:final tiles) => _plural(tiles.length, 'tile'),
        _ => _plural(a.itemCount, 'item'),
      };

  static String _plural(int n, String noun) => '$n $noun${n == 1 ? '' : 's'}';

  static String _firstImage(ActivityDef a) => switch (a) {
        MatchActivity(:final items) => items.first.prompt.image ?? items.first.options.first.image,
        SequenceActivity(:final items) => items.first.steps.first.image,
        ChoiceBoardActivity(:final tiles) => tiles.first.image,
      };
}

/// Shows an activity's pictures so content authors can eyeball them on a phone.
class ActivityPreviewScreen extends ConsumerWidget {
  const ActivityPreviewScreen({super.key, required this.activityId});

  final String activityId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = ref.watch(contentProvider).value?.byId(activityId);
    if (activity == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Activity not found')));
    }
    final cards = switch (activity) {
      MatchActivity(:final items) => [for (final i in items) (i.prompt.image ?? i.correctOption.image, i.prompt.text)],
      SequenceActivity(:final items) => [for (final s in items.first.steps) (s.image, s.label)],
      ChoiceBoardActivity(:final tiles) => [for (final t in tiles) (t.image, t.label)],
    };
    return Scaffold(
      appBar: AppBar(title: Text(activity.title)),
      body: GridView.extent(
        padding: const EdgeInsets.all(AkSizes.pagePadding),
        maxCrossAxisExtent: 200,
        mainAxisSpacing: AkSizes.targetGap,
        crossAxisSpacing: AkSizes.targetGap,
        children: [for (final (image, label) in cards) AkImage(image, label: label)],
      ),
    );
  }
}
