import 'package:go_router/go_router.dart';

import '../features/content_check/content_check_screen.dart';

GoRouter buildRouter() => GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const ContentCheckScreen(),
      routes: [
        GoRoute(
          path: 'activity/:id',
          builder: (context, state) => ActivityPreviewScreen(activityId: state.pathParameters['id']!),
        ),
      ],
    ),
  ],
);
