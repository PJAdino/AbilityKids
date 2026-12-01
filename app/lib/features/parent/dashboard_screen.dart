import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/children_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/content/models.dart';
import '../../data/db/database.dart';
import '../../shared/ak_image.dart';
import 'sync_status.dart';

/// A parent's view of one child's play (docs/01 §7). Computed on the phone, so
/// it works offline. Describes what happened; never labels the child.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, required this.childId, this.now});

  final String childId;

  /// For tests.
  final DateTime? now;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final child = ref.watch(childProvider(widget.childId)).value;
    final bundle = ref.watch(contentProvider).value;
    final attempts = ref.watch(attemptsProvider(widget.childId)).value;
    if (child == null || bundle == null || attempts == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final now = widget.now ?? DateTime.now();
    final p = Progress.from(attempts, bundle, now: now, days: _days);
    final text = Theme.of(context).textTheme;

    Widget section(String title, Widget body, {String? help}) => Card(
          margin: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleLarge),
                if (help != null) Text(help, style: text.bodySmall!.copyWith(color: AkColors.inkSoft)),
                const SizedBox(height: 10),
                body,
              ],
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(
        title: Text("${child.nickname}'s progress"),
        leading: BackButton(onPressed: () => context.go('/parent')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AkSizes.pagePadding),
          children: [
            Row(
              children: [
                _Stat(key: const ValueKey('stat-stars'), image: 'assets/ui/star.png', value: '${p.stars}', label: p.stars == 1 ? 'star' : 'stars'),
                const SizedBox(width: 12),
                _Stat(
                  key: const ValueKey('stat-stickers'),
                  image: 'assets/ui/sticker_book.png',
                  value: '${p.stickers.length}/${bundle.stickers.length}',
                  label: 'stickers',
                ),
                const SizedBox(width: 12),
                _Stat(
                  key: const ValueKey('stat-week'),
                  image: 'assets/ui/check.png',
                  value: '${p.playedLast7Days}',
                  label: 'played this week',
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (attempts.isEmpty)
              section('Nothing yet', Text('${child.nickname} hasn\'t played yet. Progress appears here after the first activity.')),
            if (attempts.isNotEmpty) ...[
              section(
                'Recent activity',
                Column(children: [for (final r in p.recent) _RecentRow(row: r, now: now)]),
              ),
              section(
                'Skills practised',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<int>(
                      key: const ValueKey('skills-range'),
                      segments: const [
                        ButtonSegment(value: 7, label: Text('7 days')),
                        ButtonSegment(value: 30, label: Text('30 days')),
                      ],
                      selected: {_days},
                      onSelectionChanged: (s) => setState(() => _days = s.first),
                    ),
                    const SizedBox(height: 12),
                    if (p.skills.isEmpty) Text('Nothing played in the last $_days days.', style: text.bodyMedium),
                    for (final e in p.skills.entries)
                      _Bar(label: e.key.title, value: e.value, max: p.skills.values.reduce((a, b) => a > b ? a : b), unit: e.value == 1 ? 'time' : 'times'),
                  ],
                ),
              ),
              section(
                'Support used',
                Column(children: [for (final s in p.support) _SupportRow(s: s)]),
                help: 'Finished runs per activity. Using hints is part of learning.',
              ),
            ],
            if (p.stickers.isNotEmpty) section('Stickers', StickerShelf(stickers: p.stickers, bundle: bundle)),
            if (p.suggestions.isNotEmpty)
              section(
                'Try this at home',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in p.suggestions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  '),
                            Expanded(child: Text(s, style: text.bodyLarge)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SyncStatusLine(),
            const SizedBox(height: 12),
            Text(
              'This shows what ${child.nickname} did in AbilityKids. It isn\'t an assessment of development.',
              key: const ValueKey('dashboard-footer'),
              style: text.bodySmall!.copyWith(color: AkColors.inkSoft),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Everything the dashboard shows, computed from attempts (pure, testable).
class Progress {
  const Progress({
    required this.stars,
    required this.stickers,
    required this.playedLast7Days,
    required this.recent,
    required this.skills,
    required this.support,
    required this.suggestions,
  });

  final int stars;
  final Set<String> stickers;
  final int playedLast7Days;
  final List<RecentRun> recent;
  final Map<SkillArea, int> skills;
  final List<SupportSummary> support;
  final List<String> suggestions;

  static Progress from(List<AttemptRow> attempts, ContentBundle bundle, {required DateTime now, int days = 7}) {
    final sorted = [...attempts]..sort((a, b) => b.endedAt.compareTo(a.endedAt));
    final rewards = Rewards.from(attempts, bundle);
    final since = now.subtract(Duration(days: days));
    final skills = <SkillArea, int>{};
    for (final a in sorted.where((a) => a.endedAt.isAfter(since))) {
      final area = bundle.byId(a.activityId)?.skillArea;
      if (area != null) skills[area] = (skills[area] ?? 0) + 1;
    }
    final byActivity = <String, List<AttemptRow>>{};
    for (final a in sorted.where((a) => a.outcome == 'completed')) {
      byActivity.putIfAbsent(a.activityId, () => []).add(a);
    }
    final suggestions = <String>[];
    for (final a in sorted.where((a) => a.outcome == 'completed')) {
      final s = bundle.suggestions[bundle.byId(a.activityId)?.suggestionId];
      if (s != null && !suggestions.contains(s)) suggestions.add(s);
      if (suggestions.length == 3) break;
    }
    return Progress(
      stars: rewards.stars,
      stickers: rewards.stickers,
      playedLast7Days: sorted.where((a) => a.endedAt.isAfter(now.subtract(const Duration(days: 7)))).length,
      recent: [
        for (final a in sorted.take(20)) RecentRun(title: bundle.byId(a.activityId)?.title ?? a.activityId, at: a.endedAt, phrase: outcomePhrase(a)),
      ],
      skills: Map.fromEntries(skills.entries.toList()..sort((a, b) => b.value.compareTo(a.value))),
      support: [
        for (final e in byActivity.entries)
          SupportSummary(
            title: bundle.byId(e.key)?.title ?? e.key,
            finished: e.value.length,
            onTheirOwn: e.value.where((a) => a.assistance == 'independent').length,
          ),
      ],
      suggestions: suggestions,
    );
  }

  /// Plain words for one run (design §7). Describes, never judges.
  static String outcomePhrase(AttemptRow a) {
    if (a.outcome != 'completed') return 'Stopped early';
    return switch (a.assistance) {
      'independent' => 'Completed on their own',
      'retry' => 'Completed after trying again',
      'hint' => 'Completed with a hint',
      'demonstration' => 'Completed after a demonstration',
      _ => 'Completed',
    };
  }
}

class RecentRun {
  const RecentRun({required this.title, required this.at, required this.phrase});
  final String title;
  final DateTime at;
  final String phrase;
}

class SupportSummary {
  const SupportSummary({required this.title, required this.finished, required this.onTheirOwn});
  final String title;
  final int finished;
  final int onTheirOwn;
}

/// "Today 14:05", "Yesterday 09:30", "Mon 30 Nov".
String friendlyWhen(DateTime at, DateTime now) {
  final local = at.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final hm = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today $hm';
  if (diff == 1) return 'Yesterday $hm';
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[local.weekday - 1]} ${local.day} ${months[local.month - 1]}';
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.image, required this.value, required this.label});

  final String image;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AkColors.card, borderRadius: BorderRadius.circular(20)),
        child: Column(
          children: [
            Image.asset(image, width: 36, height: 36),
            Text(value, style: text.headlineSmall),
            Text(label, textAlign: TextAlign.center, style: text.bodySmall!.copyWith(color: AkColors.inkSoft)),
          ],
        ),
      ),
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({required this.row, required this.now});

  final RecentRun row;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.title, style: text.titleSmall),
                Text(row.phrase, style: text.bodyMedium),
              ],
            ),
          ),
          Text(friendlyWhen(row.at, now), style: text.bodySmall!.copyWith(color: AkColors.inkSoft)),
        ],
      ),
    );
  }
}

/// One thin horizontal bar, single colour, value written as text (no legend needed).
class _Bar extends StatelessWidget {
  const _Bar({required this.label, required this.value, required this.max, required this.unit});

  final String label;
  final int value;
  final int max;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: text.bodyMedium)),
              Text('$value $unit', style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : value / max,
              minHeight: 10,
              color: AkColors.sky,
              backgroundColor: AkColors.sky.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

class _SupportRow extends StatelessWidget {
  const _SupportRow({required this.s});

  final SupportSummary s;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final withHelp = s.finished - s.onTheirOwn;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.title, style: text.titleSmall),
          Text(
            '${s.finished} finished: ${s.onTheirOwn} on their own, $withHelp with some help',
            style: text.bodyMedium,
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: s.finished == 0 ? 0 : s.onTheirOwn / s.finished,
              minHeight: 10,
              color: AkColors.leaf,
              backgroundColor: AkColors.leaf.withValues(alpha: 0.18),
            ),
          ),
        ],
      ),
    );
  }
}

/// The stickers earned so far.
class StickerShelf extends StatelessWidget {
  const StickerShelf({super.key, required this.stickers, required this.bundle});

  final Set<String> stickers;
  final ContentBundle bundle;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          for (final id in stickers)
            if (bundle.stickers[id] case final s?) AkImage(s.image, label: s.label, size: 48),
        ],
      );
}
