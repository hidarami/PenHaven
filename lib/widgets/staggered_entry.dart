import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// STAGGERED ENTRANCE
// Fades and lifts a list item in, a little after the one before it.
// Cheap: one short controller per item, transform and opacity only.
// ─────────────────────────────────────────────────────────────────────────────

class StaggeredEntry extends StatefulWidget {
  final Widget child;
  final Duration delay;
  const StaggeredEntry({super.key, required this.child, required this.delay});

  @override
  State<StaggeredEntry> createState() => _StaggeredEntryState();
}

class _StaggeredEntryState extends State<StaggeredEntry>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 380));
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween(begin: const Offset(0, 0.04), end: Offset.zero)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    Future.delayed(widget.delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _opacity,
        child: SlideTransition(position: _slide, child: widget.child),
      );
}
