import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';
import 'pressable_scale.dart';

/// Primary action pill (Watch Now / Play / Claim): full-pill silhouette with
/// the 135° cyan→teal gradient, obsidian bold text and a focused cyan glow.
class StreamXPrimaryButton extends StatelessWidget {
  const StreamXPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.height = 56,
    this.expand = false,
    this.childOverride,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool expand;

  /// Optional fully-custom content (e.g. a loading spinner) that replaces
  /// the standard icon+label row.
  final Widget? childOverride;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;

    Widget button = Material(
      color: Colors.transparent,
      child: Ink(
        height: height,
        decoration: BoxDecoration(
          gradient: StreamXColors.primaryGradient,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          boxShadow: enabled ? const [BoxShadow(color: StreamXColors.primaryGlow, blurRadius: 24, offset: Offset(0, 0))] : null,
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          onTap: null,
          child: Center(
            child: childOverride ??
                Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: StreamXColors.onPrimary),
                  const SizedBox(width: StreamXSpacing.sm),
                ],
                Text(
                  label,
                  style: StreamXTypography.labelLarge.copyWith(
                    color: StreamXColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!enabled) {
      button = IgnorePointer(
        child: Opacity(opacity: 0.45, child: button),
      );
    }

    if (expand) {
      button = SizedBox(width: double.infinity, child: button);
    }

    if (enabled) {
      button = PressableScale(onTap: onPressed!, child: button);
    }

    return button;
  }
}

/// Secondary action pill (Add to List / Info): glass surface with the
/// structural border and an interactive violet tint on press.
class StreamXSecondaryButton extends StatelessWidget {
  const StreamXSecondaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.height = 52,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;

    Widget button = Material(
      color: Colors.transparent,
      child: Ink(
        height: height,
        decoration: BoxDecoration(
          color: StreamXColors.glassSurfaceHigh,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          border: Border.all(color: StreamXColors.glassBorder),
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          splashColor: const Color(0x268B5CF6),
          highlightColor: const Color(0x338B5CF6),
          onTap: null,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: StreamXColors.onSurface),
                  const SizedBox(width: StreamXSpacing.sm),
                ],
                Text(
                  label,
                  style: StreamXTypography.labelLarge.copyWith(
                    color: enabled
                        ? StreamXColors.onSurface
                        : StreamXColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (expand) {
      button = SizedBox(width: double.infinity, child: button);
    }

    if (enabled) {
      button = PressableScale(onTap: onPressed!, child: button);
    }

    return button;
  }
}

/// Circular glass icon button used in the top app bars of the design.
class StreamXGlassIconButton extends StatelessWidget {
  const StreamXGlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.semanticLabel,
    this.size = 44,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? semanticLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget button = Material(
      color: Colors.transparent,
      child: Ink(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: StreamXColors.glassSurfaceHigh,
          shape: BoxShape.circle,
          border: Border.all(color: StreamXColors.glassBorder),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          splashColor: const Color(0x2606B6D4),
          onTap: null,
          child: Icon(
            icon,
            size: size * 0.48,
            color: StreamXColors.onSurface,
            semanticLabel: semanticLabel,
          ),
        ),
      ),
    );

    if (onPressed != null) {
      return PressableScale(onTap: onPressed!, child: button);
    }
    return button;
  }
}
