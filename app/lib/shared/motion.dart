import 'package:material_ui/material_ui.dart';

import '../features/activity/engine/preferences.dart';

/// Makes the child's animation preference available to every widget below it.
/// normal = full playful motion; reduced = shorter, smaller, no spinning; off = still.
class MotionScope extends InheritedWidget {
  const MotionScope({super.key, required this.level, required super.child});

  final MotionLevel level;

  static MotionLevel of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MotionScope>();
    if (scope != null) return scope.level;
    // Outside an activity: still honour the OS setting.
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false ? MotionLevel.reduced : MotionLevel.normal;
  }

  /// [normal] scaled for the level: reduced is quicker, off is instant.
  static Duration duration(BuildContext context, Duration normal) => switch (of(context)) {
        MotionLevel.normal => normal,
        MotionLevel.reduced => normal * 0.6,
        MotionLevel.off => Duration.zero,
      };

  /// How far/large movement should be: 1, 0.4 or 0.
  static double amplitude(BuildContext context) => switch (of(context)) {
        MotionLevel.normal => 1,
        MotionLevel.reduced => 0.4,
        MotionLevel.off => 0,
      };

  @override
  bool updateShouldNotify(MotionScope oldWidget) => level != oldWidget.level;
}
