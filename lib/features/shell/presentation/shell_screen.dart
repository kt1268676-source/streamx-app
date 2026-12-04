import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../player/presentation/mini_player_bar.dart';
import 'streamx_bottom_nav_bar.dart';

/// Bottom-navigation host for the five main tabs. Uses go_router's
/// [StatefulNavigationShell] so each tab keeps its own navigation stack.
/// V4.2: renders the persistent mini-player bar above the nav while a
/// playback session exists.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      body: shell,
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const StreamXMiniPlayerBar(),
          StreamXBottomNavBar(
            currentIndex: shell.currentIndex,
            onSelect: (int index) {
              ref.read(feedbackServiceProvider).trigger(FeedbackType.tabSwitch);
              shell.goBranch(
                index,
                // Restores the branch's initial location when re-tapping active tab.
                initialLocation: index == shell.currentIndex,
              );
            },
          ),
        ],
      ),
    );
  }
}
