import 'package:flutter/material.dart';

import '../config/labels.dart';
import 'liquid_nav_bar.dart';

// The app's bottom navigation: Write, Shelf, a New action, then Read (once the
// community is on) and You. See [LiquidNavBar] for how it moves.

class MainBottomNav extends StatelessWidget {
  final int currentIndex;
  final bool showSanctuary;
  final ValueChanged<int> onTabSelected;

  /// Starts a new piece. [origin] is where the liquid reveal grows from.
  final Future<void> Function(Offset origin) onAddPressed;

  const MainBottomNav({
    super.key,
    required this.currentIndex,
    required this.showSanctuary,
    required this.onTabSelected,
    required this.onAddPressed,
  });

  @override
  Widget build(BuildContext context) {
    // Items in bar order, each with the tab index it opens (null = action).
    final entries = <(LiquidNavItem, int?)>[
      (const LiquidNavItem(icon: Icons.edit_note_rounded, label: Labels.tabWrite), 0),
      (const LiquidNavItem(icon: Icons.menu_book_rounded, label: Labels.tabShelf), 1),
      (const LiquidNavItem(icon: Icons.add_rounded, label: Labels.actionNew, isAction: true), null),
      if (showSanctuary)
        (const LiquidNavItem(icon: Icons.auto_stories_rounded, label: Labels.tabRead), 2),
      (const LiquidNavItem(icon: Icons.person_rounded, label: Labels.tabYou), showSanctuary ? 3 : 2),
    ];

    final selected = entries.indexWhere((e) => e.$2 == currentIndex);

    return LiquidNavBar(
      items: [for (final e in entries) e.$1],
      selectedIndex: selected < 0 ? 0 : selected,
      onSelect: (i) {
        final tab = entries[i].$2;
        if (tab != null) onTabSelected(tab);
      },
      onAction: (i, origin) => onAddPressed(origin),
    );
  }
}
