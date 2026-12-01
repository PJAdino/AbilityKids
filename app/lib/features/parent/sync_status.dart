import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/auth/session.dart';
import '../../data/sync/sync_service.dart';

/// "Backed up 5 minutes ago" / why it isn't. Shown in the grown-ups area only.
/// In test mode: the test-mode notice instead (nothing is backed up).
class SyncStatusLine extends ConsumerWidget {
  const SyncStatusLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncServiceProvider);
    final session = ref.watch(sessionProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([sync, session]),
      builder: (context, _) => session.testMode ? const TestModeNotice() : Row(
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


/// Says plainly that test mode keeps everything on this phone only.
class TestModeNotice extends StatelessWidget {
  const TestModeNotice({super.key, this.showActions = true});

  /// Show "Create an account" / "I have an account" (hidden where the page has its own).
  final bool showActions;

  static const title = 'Test mode: progress stays on this phone';

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('test-mode-notice'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AkColors.sunshine.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AkColors.sunshine, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.phone_android_rounded, color: AkColors.ink),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: text.titleMedium)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            "Nothing is backed up. Create an account or log in any time: the children and play "
            "on this phone come with you and get backed up.",
            style: text.bodyMedium,
          ),
          if (showActions) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: const ValueKey('test-mode-sign-up'),
                  onPressed: () => context.go('/consent'),
                  child: const Text('Create an account'),
                ),
                OutlinedButton(
                  key: const ValueKey('test-mode-log-in'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
                  onPressed: () => context.go('/login'),
                  child: const Text('I have an account'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
