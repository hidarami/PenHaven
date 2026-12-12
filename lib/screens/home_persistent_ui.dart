import 'package:flutter/material.dart';

import '../widgets/ink_button.dart';
import '../widgets/sun_moon_indicator.dart';

// ─────────────────────────────────────────────────────────────────────────────
// HOME PERSISTENT UI
// Fixed overlay that always appears above all the panels.
// Contains ONLY:
//   - Sun/Moon indicator: top-left (RESERVED: no back buttons here)
//   - Search and menu buttons: top-right, solid ink circles
//
// The menu button reports its centre so the menu can grow out of it.
// Uses Positioned inside the home screen's Stack, not an AppBar.
// ─────────────────────────────────────────────────────────────────────────────

class HomePersistentUI extends StatefulWidget {
  final ValueChanged<Offset> onMenuTap;
  final VoidCallback onSearchTap;

  const HomePersistentUI({
    super.key,
    required this.onMenuTap,
    required this.onSearchTap,
  });

  @override
  State<HomePersistentUI> createState() => _HomePersistentUIState();
}

class _HomePersistentUIState extends State<HomePersistentUI> {
  final GlobalKey _menuKey = GlobalKey();

  void _openMenu() {
    final box = _menuKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    widget.onMenuTap(box.localToGlobal(box.size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Padding(
        padding: EdgeInsets.only(top: topPadding + 8, left: 24, right: 20),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Sun/Moon indicator, top-left, ALWAYS. No back button here.
            const SunMoonIndicator(),

            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkButton(
                  icon: Icons.search_rounded,
                  semanticLabel: 'Search',
                  onTap: widget.onSearchTap,
                ),
                const SizedBox(width: 10),
                KeyedSubtree(
                  key: _menuKey,
                  child: InkButton(
                    icon: Icons.menu_rounded,
                    semanticLabel: 'Menu',
                    onTap: _openMenu,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
