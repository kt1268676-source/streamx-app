import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/providers/app_providers.dart';
import 'router/streamx_router.dart';
import 'theme/streamx_theme.dart';

/// Root widget of StreamX. Dark-only per the Stitch nocturnal design;
/// the theme mode controller can flip it later without touching this file.
class StreamXApp extends ConsumerWidget {
  const StreamXApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(streamXRouterProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final ThemeData theme = buildStreamXTheme();

    return MaterialApp.router(
      title: 'StreamX',
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: theme,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
