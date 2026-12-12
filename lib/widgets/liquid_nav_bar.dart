import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';
import '../theme/motion.dart';

// ─────────────────────────────────────────────────────────────────────────────
// LIQUID NAV BAR
// A bottom bar with a smooth scoop cut into its top edge and a solid circle
// sitting in it, above the active tab. When you change tab the circle glides
// to the new one on a critically damped spring, and the scoop travels with
// it, stretching a little with speed like a bead of liquid.
//
// Inactive tabs show an icon and a label. The circle holds the active icon.
// An "action" item (the + for a new piece) behaves like a tab visually: the
// circle glides to it, runs the action, and glides back when it is done.
// ─────────────────────────────────────────────────────────────────────────────

class LiquidNavItem {
  const LiquidNavItem({
    required this.icon,
    required this.label,
    this.isAction = false,
  });

  final IconData icon;
  final String label;

  /// An item that does something instead of showing a page.
  final bool isAction;
}

class LiquidNavBar extends StatefulWidget {
  const LiquidNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
    required this.onAction,
  });

  final List<LiquidNavItem> items;

  /// Index into [items] of the current page (never an action item).
  final int selectedIndex;

  final ValueChanged<int> onSelect;

  /// Runs an action item. [origin] is the circle's centre in screen
  /// coordinates, where a liquid reveal can grow from.
  final Future<void> Function(int index, Offset origin) onAction;

  @override
  State<LiquidNavBar> createState() => _LiquidNavBarState();
}

class _LiquidNavBarState extends State<LiquidNavBar>
    with SingleTickerProviderStateMixin {
  static const double _barHeight = 64;
  static const double _overhang = 30;
  static const double _circleRadius = 25;

  late final AnimationController _pos = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  int? _actionIndex;

  @override
  void didUpdateWidget(LiquidNavBar old) {
    super.didUpdateWidget(old);
    if (_actionIndex != null) return;
    if (old.selectedIndex != widget.selectedIndex ||
        old.items.length != widget.items.length) {
      _pos.springTo(widget.selectedIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  Offset _circleOrigin(int i, double width) {
    final box = context.findRenderObject() as RenderBox;
    final slotW = width / widget.items.length;
    return box.localToGlobal(Offset((i + 0.5) * slotW, _overhang + 4));
  }

  Future<void> _tap(int i, double width) async {
    if (_actionIndex != null) return;
    HapticFeedback.selectionClick();
    final item = widget.items[i];
    if (!item.isAction) {
      widget.onSelect(i);
      _pos.springTo(i.toDouble());
      return;
    }
    final origin = _circleOrigin(i, width);
    setState(() => _actionIndex = i);
    _pos.springTo(i.toDouble());
    try {
      await widget.onAction(i, origin);
    } finally {
      if (mounted) {
        setState(() => _actionIndex = null);
        _pos.springTo(widget.selectedIndex.toDouble());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final totalHeight = _overhang + _barHeight + bottomInset;
    final n = widget.items.length;

    return SizedBox(
      height: totalHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final slotW = w / n;
          return AnimatedBuilder(
            animation: _pos,
            builder: (context, _) {
              final pos = _pos.value.clamp(-0.4, n - 0.6);
              final cx = (pos + 0.5) * slotW;
              final speed = _pos.velocity.abs();
              final stretch = (speed * 0.05).clamp(0.0, 0.3);
              final nearest = pos.round().clamp(0, n - 1);

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // The bar and its scoop.
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _BarPainter(
                        top: _overhang,
                        cx: cx,
                        cy: _overhang + 4,
                        notchRadius: _circleRadius + 7 + stretch * 6,
                        fill: AppColors.paper,
                        edge: AppColors.ink.withValues(alpha: 0.12),
                        shadow: AppColors.dark
                            ? Colors.white.withValues(alpha: 0.07)
                            : Colors.black.withValues(alpha: 0.12),
                      ),
                    ),
                  ),

                  // Tabs.
                  for (int i = 0; i < n; i++)
                    Positioned(
                      left: i * slotW,
                      width: slotW,
                      top: _overhang,
                      bottom: 0,
                      child: _Slot(
                        item: widget.items[i],
                        selected: i == nearest,
                        // Icons fade as the circle arrives and return as it
                        // leaves, so they never overlap it.
                        iconOpacity: ((pos - i).abs() * 1.6).clamp(0.0, 1.0),
                        onTap: () => _tap(i, w),
                      ),
                    ),

                  // The circle.
                  Positioned(
                    left: cx - _circleRadius * (1 + stretch),
                    top: _overhang + 4 - _circleRadius * (1 - stretch * 0.6),
                    width: _circleRadius * 2 * (1 + stretch),
                    height: _circleRadius * 2 * (1 - stretch * 0.6),
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          shape: BoxShape.circle,
                          boxShadow: SoftShadow.of(lift: 0.6),
                        ),
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: const SpringCurve(seconds: 0.4),
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(scale: anim, child: child),
                            ),
                            child: Icon(
                              widget.items[nearest].icon,
                              key: ValueKey(nearest),
                              size: 24,
                              color: AppColors.paper,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Slot extends StatelessWidget {
  const _Slot({
    required this.item,
    required this.selected,
    required this.iconOpacity,
    required this.onTap,
  });

  final LiquidNavItem item;
  final bool selected;
  final double iconOpacity;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.dark ? AppColors.mutedDark : AppColors.mutedLight;
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: Pressable(
        onTap: onTap,
        scale: 0.92,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            const SizedBox(height: 14),
            Opacity(
              opacity: iconOpacity,
              child: Icon(item.icon, size: 24, color: AppColors.ink),
            ),
            const SizedBox(height: 4),
            Text(
              item.label,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                height: 1.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.ink : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.top,
    required this.cx,
    required this.cy,
    required this.notchRadius,
    required this.fill,
    required this.edge,
    required this.shadow,
  });

  final double top;
  final double cx;
  final double cy;
  final double notchRadius;
  final Color fill;
  final Color edge;
  final Color shadow;

  static const double _corner = 28;

  Path _path(Size size) {
    final w = size.width;
    final h = size.height;
    final rN = notchRadius;
    final dy = cy - top;
    final xj = math.sqrt(math.max(rN * rN - dy * dy, 1));

    // Where the scoop's fillets start on the flat edge.
    final leftFlat = cx - xj;
    final rightFlat = cx + xj;
    final fl = math.min(11.0, math.max(2.0, leftFlat - 1));
    final fr = math.min(11.0, math.max(2.0, w - rightFlat - 1));

    const a = 62 * math.pi / 180;
    final bx = rN * math.sin(a);
    final by = cy + rN * math.cos(a);
    final tangent = Offset(math.cos(a), math.sin(a));
    final tangent2 = Offset(math.cos(a), -math.sin(a));
    const k = 13.0;

    final aL = Offset(math.max(0, leftFlat - fl), top);
    final bL = Offset(cx - bx, by);
    final aR = Offset(math.min(w, rightFlat + fr), top);
    final bR = Offset(cx + bx, by);

    final cornerL = math.min(_corner, aL.dx);
    final cornerR = math.min(_corner, w - aR.dx);

    final p = Path()
      ..moveTo(0, h)
      ..lineTo(0, top + cornerL);
    if (cornerL > 0) {
      p.cubicTo(0, top + cornerL * 0.38, cornerL * 0.38, top, cornerL, top);
    }
    p
      ..lineTo(aL.dx, top)
      ..cubicTo(aL.dx + fl * 0.5, top, bL.dx - tangent.dx * k,
          bL.dy - tangent.dy * k, bL.dx, bL.dy)
      ..arcToPoint(bR, radius: Radius.circular(rN), clockwise: false)
      ..cubicTo(bR.dx + tangent2.dx * k, bR.dy + tangent2.dy * k,
          aR.dx - fr * 0.5, top, aR.dx, top)
      ..lineTo(w - cornerR, top);
    if (cornerR > 0) {
      p.cubicTo(w - cornerR * 0.38, top, w, top + cornerR * 0.38, w,
          top + cornerR);
    }
    p
      ..lineTo(w, h)
      ..close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = _path(size);
    // Wide, faint shadow above the bar.
    canvas.drawPath(
      path.shift(const Offset(0, -3)),
      Paint()
        ..color = shadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = edge,
    );
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.cx != cx ||
      old.notchRadius != notchRadius ||
      old.fill != fill ||
      old.edge != edge ||
      old.shadow != shadow;
}
