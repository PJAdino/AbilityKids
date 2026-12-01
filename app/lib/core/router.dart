import 'package:go_router/go_router.dart';

import '../features/activity/activity_screen.dart';
import '../features/playground/playground_screen.dart';

GoRouter buildRouter() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const PlaygroundScreen(),
      routes: [
        GoRoute(
          path: 'play/:id',
          builder: (context, state) => ActivityScreen(activityId: state.pathParameters['id']!),
        ),
      ],
    ),
  ],
);
