import 'package:go_router/go_router.dart';

import '../data/auth/session.dart';
import '../data/content/models.dart';
import '../features/activity/activity_screen.dart';
import '../features/child/child_screens.dart';
import '../features/parent/auth_screens.dart';
import '../features/parent/dashboard_screen.dart';
import '../features/parent/parent_screens.dart';

const _signedOutPaths = ['/welcome', '/consent', '/register', '/verify', '/login'];

/// Signed out → account screens only. Signed in → child mode by default
/// (it's what a child opens the app into); the grown-ups area sits behind the gate.
/// Test mode (no account) → everything, including the account screens so the
/// tester can sign up or log in later and keep what they made.
GoRouter buildRouter(Session session) => GoRouter(
      refreshListenable: session,
      initialLocation: '/',
      redirect: (context, state) {
        final path = state.matchedLocation;
        final onAuth = _signedOutPaths.any(path.startsWith);
        if (session.testMode) return null;
        if (!session.signedIn) return onAuth ? null : '/welcome';
        // Just signed in: set up children first.
        if (onAuth) return '/parent';
        return null;
      },
      routes: [
        GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
        GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
        GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
        GoRoute(
          path: '/verify',
          builder: (_, s) => VerifyScreen(email: s.uri.queryParameters['email'] ?? session.pendingEmail ?? ''),
        ),
        GoRoute(
          path: '/login',
          builder: (_, s) => LoginScreen(
            email: s.uri.queryParameters['email'],
            justVerified: s.uri.queryParameters['verified'] == '1',
          ),
        ),

        // Grown-ups area (reached through the parental gate from child mode).
        GoRoute(
          path: '/parent',
          builder: (_, _) => const ChildrenListScreen(),
          routes: [
            GoRoute(path: 'add', builder: (_, _) => const ChildEditScreen()),
            GoRoute(path: 'account', builder: (_, _) => const AccountScreen()),
            GoRoute(
              path: 'child/:id',
              builder: (_, s) => ChildEditScreen(childId: s.pathParameters['id']),
              routes: [
                GoRoute(path: 'settings', builder: (_, s) => PreferencesScreen(childId: s.pathParameters['id']!)),
                GoRoute(path: 'progress', builder: (_, s) => DashboardScreen(childId: s.pathParameters['id']!)),
              ],
            ),
          ],
        ),

        // Child mode.
        GoRoute(path: '/', builder: (_, _) => const WhoIsPlayingScreen()),
        GoRoute(
          path: '/child/:cid',
          builder: (_, s) => WorldScreen(childId: s.pathParameters['cid']!),
          routes: [
            GoRoute(
              path: 'env/:env',
              builder: (_, s) => EnvironmentScreen(
                childId: s.pathParameters['cid']!,
                environment: Environment.fromJson(s.pathParameters['env']!),
              ),
            ),
            GoRoute(
              path: 'play/:aid',
              builder: (_, s) => ActivityScreen(childId: s.pathParameters['cid']!, activityId: s.pathParameters['aid']!),
            ),
            GoRoute(path: 'stickers', builder: (_, s) => StickerBookScreen(childId: s.pathParameters['cid']!)),
            GoRoute(path: 'break', builder: (_, s) => BreakScreen(childId: s.pathParameters['cid']!)),
          ],
        ),
      ],
    );
