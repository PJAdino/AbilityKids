import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait only for now: the screen doesn't flip when a child tilts the phone,
  // and the game layouts are designed for portrait. Landscape layouts: later (docs/01 §3.4).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: AbilityKidsApp()));
}

class AbilityKidsApp extends StatefulWidget {
  const AbilityKidsApp({super.key});

  @override
  State<AbilityKidsApp> createState() => _AbilityKidsAppState();
}

class _AbilityKidsAppState extends State<AbilityKidsApp> {
  late final GoRouter _router = buildRouter();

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
