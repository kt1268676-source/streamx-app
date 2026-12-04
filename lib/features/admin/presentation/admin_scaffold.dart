import 'package:flutter/material.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';

/// Shared admin sub-screen chrome (editor / title manager): canvas
/// background, back composer and a compact StreamX app bar.
class SecuredScaffold {
  const SecuredScaffold({
    required this.title,
    this.onBack,
  });

  final String title;
  final VoidCallback? onBack;

  Widget body(Widget child) {
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        backgroundColor: StreamXColors.canvas,
        leading: onBack != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: onBack,
              )
            : null,
        title: Text(
          title,
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
      ),
      body: SafeArea(child: child),
    );
  }
}
