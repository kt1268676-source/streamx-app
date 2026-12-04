import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';
import 'streamx_buttons.dart';

/// Shortens a raw exception/provider message for inline polite display.
/// Provider stack traces are far too long for a status card.
String describeError(Object? error) {
  if (error == null) {
    return 'Unknown error.';
  }
  return error.toString().split('\n').map((String line) => line.trim()).first;
}

/// Centred loading state used by all async StreamX features.
class LoadingView extends StatelessWidget {
  const LoadingView({
    super.key,
    this.title,
    this.subtitle,
  });

  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(strokeWidth: 3),
          if (title != null) ...[
            const SizedBox(height: StreamXSpacing.md),
            Text(
              title!,
              style: StreamXTypography.titleMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
          ],
          if (subtitle != null) ...[
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              subtitle!,
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

/// Centred empty state with an optional action.
class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: StreamXColors.glassSurfaceHigh,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: StreamXColors.glassBorder),
                ),
              ),
              child: Icon(icon, size: 28, color: StreamXColors.textMuted),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              title,
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              subtitle,
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: StreamXSpacing.lg),
              StreamXSecondaryButton(
                label: actionLabel!,
                onPressed: onAction,
                height: 44,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Centred error state with a retry hook.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.title,
    required this.subtitle,
    this.onRetry,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: StreamXColors.errorContainer,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: StreamXColors.error),
                ),
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 28,
                color: StreamXColors.error,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              title,
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              subtitle,
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.textMuted,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: StreamXSpacing.lg),
              StreamXSecondaryButton(
                label: 'Try Again',
                onPressed: onRetry,
                icon: Icons.refresh_rounded,
                height: 44,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
