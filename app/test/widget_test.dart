import 'package:abilitykids/data/content/content_repository.dart';
import 'package:abilitykids/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

void main() {
  testWidgets('content check lists bundled activities and opens one', (tester) async {
    final bundle = loadRepoContent();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [contentProvider.overrideWith((ref) async => bundle)],
        child: const AbilityKidsApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('${bundle.activities.length} activities bundled'), findsOneWidget);
    expect(find.text('Animal Village'), findsOneWidget);
    for (final a in bundle.activities) {
      expect(find.byKey(ValueKey('activity-${a.id}')), findsOneWidget, reason: a.id);
    }

    await tester.tap(find.byKey(const ValueKey('activity-routine_wash_hands')));
    await tester.pumpAndSettle();
    // Images aren't delivered yet, so placeholders show the step labels.
    expect(find.text('Use soap'), findsOneWidget);
  });
}
