import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "All done for now" (docs/01 §3.2): a natural stopping point after 5
/// activities or 15 minutes, whichever comes first. Counts scored activities
/// played since the child entered child mode; the talk board doesn't count.
class PlayTime {
  const PlayTime({required this.startedAt, this.activities = 0});

  final DateTime startedAt;
  final int activities;

  static const maxActivities = 5;
  static const maxDuration = Duration(minutes: 15);

  bool shouldStop(DateTime now) => activities >= maxActivities || now.difference(startedAt) >= maxDuration;
}

class PlayTimeTracker extends Notifier<PlayTime> {
  PlayTimeTracker([this._clock = DateTime.now]);

  final DateTime Function() _clock;

  @override
  PlayTime build() => PlayTime(startedAt: _clock());

  /// A new play session: entering child mode, or a grown-up chose "keep playing".
  void restart() => state = PlayTime(startedAt: _clock());

  void activityPlayed() => state = PlayTime(startedAt: state.startedAt, activities: state.activities + 1);

  bool get shouldStop => state.shouldStop(_clock());
}

final playTimeProvider = NotifierProvider<PlayTimeTracker, PlayTime>(PlayTimeTracker.new);
