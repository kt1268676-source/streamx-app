import 'package:flutter/material.dart';

/// Nav items for the StreamX bottom bar, mirroring the Stitch design:
/// Home, Manga, Explore, Rewards (BONUS pill), Profile.
enum StreamXNavBadge { none, bonus, pass }

class StreamXNavItem {
  const StreamXNavItem({
    required this.label,
    required this.selectedIcon,
    required this.unselectedIcon,
    this.badge = StreamXNavBadge.none,
  });

  final String label;
  final IconData selectedIcon;
  final IconData unselectedIcon;
  final StreamXNavBadge badge;
}

const List<StreamXNavItem> streamXNavItems = [
  StreamXNavItem(
    label: 'Home',
    selectedIcon: Icons.home_rounded,
    unselectedIcon: Icons.home_outlined,
  ),
  StreamXNavItem(
    label: 'Manga',
    selectedIcon: Icons.menu_book_rounded,
    unselectedIcon: Icons.menu_book_outlined,
  ),
  StreamXNavItem(
    label: 'Explore',
    selectedIcon: Icons.explore_rounded,
    unselectedIcon: Icons.explore_outlined,
  ),
  StreamXNavItem(
    label: 'Rewards',
    selectedIcon: Icons.paid_rounded,
    unselectedIcon: Icons.paid_outlined,
    badge: StreamXNavBadge.bonus,
  ),
  StreamXNavItem(
    label: 'Profile',
    selectedIcon: Icons.person_rounded,
    unselectedIcon: Icons.person_outline_rounded,
  ),
];
