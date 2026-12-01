import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'data/api/auth_api.dart';
import 'data/auth/session.dart';
import 'data/children_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only for now: the screen doesn't flip when a child tilts the phone,
  // and the game layouts are designed for portrait. Landscape layouts: later (docs/01 §3.4).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final session = Session(HttpAuthApi(), SecureTokenStore());
  await session.load();
  final container = ProviderContainer(overrides: [sessionProvider.overrideWithValue(session)]);
  // The M2 test build saved play under a stand-in "Test child"; real profiles replace it.
  await container.read(childrenRepositoryProvider).removeLegacyTestChild();

  runApp(UncontrolledProviderScope(container: container, child: const AbilityKidsApp()));
}

class AbilityKidsApp extends ConsumerStatefulWidget {
  const AbilityKidsApp({super.key});

  @override
  ConsumerState<AbilityKidsApp> createState() => _AbilityKidsAppState();
}

class _AbilityKidsAppState extends ConsumerState<AbilityKidsApp> {
  late final GoRouter _router = buildRouter(ref.read(sessionProvider));

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'AbilityKids',
      debugShowCheckedModeBanner: false,
      theme: AkTheme.light(),
      routerConfig: _router,
    );
  }
}
