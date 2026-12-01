import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../activity/engine/preferences.dart';

/// Preferences used by the M2 test menu. In M3 these come from the selected
/// child's profile (child_preferences table) instead.
class PlaygroundPrefs extends Notifier<ChildPrefs> {
  @override
  ChildPrefs build() => const ChildPrefs();

  void update(ChildPrefs Function(ChildPrefs) change) => state = change(state);
}

final playgroundPrefsProvider = NotifierProvider<PlaygroundPrefs, ChildPrefs>(PlaygroundPrefs.new);
