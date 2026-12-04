import 'package:flutter/material.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import 'streamx_nav_items.dart';

/// 80px-profile glass bottom bar from the Stitch design: icons with BONUS /
/// PASS micro-pills on top, tiny labels below, cyan active state, and safe
/// inset spacing from the gesture pill.
class StreamXBottomNavBar extends StatelessWidget {
  const StreamXBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StreamXColors.glassSurface,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: StreamXColors.glassBorder),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                for (int i = 0; i < streamXNavItems.length; i++)
                  Expanded(
                    child: _StreamXNavItemTile(
                      item: streamXNavItems[i],
                      selected: i == currentIndex,
                      onTap: () => onSelect(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StreamXNavItemTile extends StatelessWidget {
  const _StreamXNavItemTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final StreamXNavItem item;
  final bool selected;
  final VoidCallback onTap;

  String? get _badgeText {
    switch (item.badge) {
      case StreamXNavBadge.none:
        return null;
      case StreamXNavBadge.bonus:
        return 'BONUS';
      case StreamXNavBadge.pass:
        return 'PASS';
    }
  }

  Color get _accent =>
      selected ? StreamXColors.primaryBright : StreamXColors.onSurface;

  @override
  Widget build(BuildContext context) {
    final String? badge = _badgeText;

    return InkResponse(
      onTap: onTap,
      radius: 32,
      splashColor: const Color(0x2606B6D4),
      highlightColor: const Color(0x1406B6D4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 44,
            height: 22,
            child: badge == null
                ? Icon(
                    selected ? item.selectedIcon : item.unselectedIcon,
                    size: 24,
                    color: _accent.withValues(
                      alpha: selected ? 1.0 : 0.55,
                    ),
                  )
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Center(
                        child: Icon(
                          selected ? item.selectedIcon : item.unselectedIcon,
                          size: 24,
                          color: _accent.withValues(
                            alpha: selected ? 1.0 : 0.55,
                          ),
                        ),
                      ),
                      Positioned(
                        top: -7,
                        right: -9,
                        child: _BadgePill(text: badge),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            item.label,
            style: StreamXTypography.labelSmall.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.2,
              color: selected
                  ? StreamXColors.primaryBright
                  : StreamXColors.onSurface.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: StreamXColors.violet,
        borderRadius: const BorderRadius.all(
          Radius.circular(StreamXRadius.pill),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        child: Text(
          text,
          style: StreamXTypography.labelSmall.copyWith(
            fontSize: 8,
            letterSpacing: 0.5,
            color: StreamXColors.onViolet,
          ),
        ),
      ),
    );
  }
}
