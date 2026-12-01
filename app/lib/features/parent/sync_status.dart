import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/sync/sync_service.dart';

/// "Backed up 5 minutes ago" / why it isn't. Shown in the grown-ups area only.
class SyncStatusLine extends ConsumerWidget {
  const SyncStatusLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncServiceProvider);
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) => Row(
        key: const ValueKey('sync-status'),
        children: [
          Icon(
            sync.problem == null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
            size: 20,
            color: AkColors.inkSoft,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              syncStatusText(sync, DateTime.now()),
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: AkColors.inkSoft),
            ),
          ),
        ],
      ),
    );
  }
}

String syncStatusText(SyncService s, DateTime now) {
  if (s.running) return 'Backing up…';
  final when = s.lastSuccess == null ? null : _ago(now.difference(s.lastSuccess!));
  return switch (s.problem) {
    SyncProblem.needsLogin => 'Log in again to back up progress.',
    SyncProblem.offline => 'No internet. Progress is safe on this phone and will back up later.',
    SyncProblem.failed => "Backup didn't finish. It will try again.",
    null => when == null ? 'Not backed up yet.' : 'Backed up $when.',
  };
}

String _ago(Duration d) {
  if (d.inMinutes < 1) return 'just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} days ago';
}
