import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router.dart';
import 'core/theme.dart';

void main() {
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
