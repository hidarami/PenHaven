import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../config/labels.dart';
import '../providers/app_state.dart';
import '../providers/palette_state.dart';
import '../theme/app_colors.dart';
import 'home_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SPLASH SCREEN — "The Letter"
//
// Cadmus is the figure of Greek myth who brought the alphabet to Greece. The
// splash tells that story in about three seconds:
//
//   1. An early angular letter (the shape behind gamma) is drawn in one ink
//      stroke, with a small drop of ink leading the line.
//   2. The stroke flows and softens into a round C.
//   3. The wordmark "Cadmus" settles in, one letter at a time.
//   4. A short line fades in underneath, then the app fades in.
//
// One controller drives everything, so it costs one repaint per frame.
// Tapping skips ahead. With "reduce motion" on, it is a short fade instead.
// ─────────────────────────────────────────────────────────────────────────────

/// The line under the wordmark.
const String kSplashTagline = Labels.tagline;

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _fullDuration = Duration(milliseconds: 3200);
  static const Duration _reducedDuration = Duration(milliseconds: 500);

  late final AnimationController _ctrl;
  bool _disposed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _fullDuration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _ctrl.duration = _reducedDuration;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    if (_disposed || !mounted) return;

    final appState = context.read<AppState>();
    context.read<PaletteState>().init();
    final loadFuture = appState.init();

    final finished = Completer<void>();
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && !finished.isCompleted) {
        finished.complete();
      }
    });
    _ctrl.forward();

    await Future.wait([loadFuture, finished.future]);
    if (_disposed || !mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, anim, __) => const HomeScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
        transitionDuration: const Duration(milliseconds: 450),
      ),
    );
  }

  void _skip() {
    if (_ctrl.isCompleted) return;
    _ctrl.animateTo(
      1.0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.watch<AppState>().isDarkMode;
    final bg = dark ? AppColors.black : AppColors.white;
    final ink = dark ? AppColors.textDark : AppColors.textLight;
    final muted = dark ? AppColors.mutedDark : AppColors.mutedLight;
    final accent = AppColors.accent.withValues(alpha: 1.0);

    return Scaffold(
      backgroundColor: bg,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _skip,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = _ctrl.value;
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 150,
                    height: 150,
                    child: CustomPaint(
                      painter: _LetterPainter(
                        draw: _phase(t, 0.04, 0.40, Curves.easeInOut),
                        morph: _phase(t, 0.40, 0.68, Curves.easeInOutCubic),
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _Wordmark(t: t, color: ink),
                  const SizedBox(height: 14),
                  Opacity(
                    opacity: _phase(t, 0.82, 1.0, Curves.easeOut),
                    child: Text(
                      kSplashTagline,
                      style: GoogleFonts.crimsonPro(
                        fontSize: 16,
                        fontStyle: FontStyle.italic,
                        letterSpacing: 1.2,
                        color: muted,
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Maps the overall progress [t] to a 0..1 value for the window [from, to].
double _phase(double t, double from, double to, Curve curve) {
  final v = ((t - from) / (to - from)).clamp(0.0, 1.0);
  return curve.transform(v);
}

// ── Wordmark ─────────────────────────────────────────────────────────────────

class _Wordmark extends StatelessWidget {
  final double t;
  final Color color;

  const _Wordmark({required this.t, required this.color});

  static const String _word = 'Cadmus';

  @override
  Widget build(BuildContext context) {
    final letters = <Widget>[];
    for (int i = 0; i < _word.length; i++) {
      final start = 0.62 + i * 0.035;
      final v = _phase(t, start, start + 0.18, Curves.easeOutCubic);
      letters.add(
        Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, (1 - v) * 10),
            child: Text(
              _word[i],
              style: GoogleFonts.crimsonPro(
                fontSize: 44,
                fontWeight: FontWeight.w600,
                letterSpacing: 3,
                color: color,
              ),
            ),
          ),
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: letters);
  }
}

// ── The letter ───────────────────────────────────────────────────────────────

/// Draws a single ink stroke that starts as an angular early letter and ends
/// as a round C. Both shapes are sampled with the same number of points, so
/// the shape can be blended point by point.
class _LetterPainter extends CustomPainter {
  /// 0..1: how much of the stroke has been drawn.
  final double draw;

  /// 0..1: how far the angular letter has flowed into the round C.
  final double morph;

  final Color color;

  const _LetterPainter({
    required this.draw,
    required this.morph,
    required this.color,
  });

  static const int _samples = 96;

  // Angular letter: a top bar and a downstroke (the shape behind gamma).
  static const Offset _a = Offset(0.76, 0.24);
  static const Offset _b = Offset(0.30, 0.24);
  static const Offset _c = Offset(0.30, 0.78);

  static Offset _angular(double s) {
    const firstLen = 0.46; // length of the top bar
    if (s <= firstLen) {
      return Offset.lerp(_a, _b, s / firstLen)!;
    }
    return Offset.lerp(_b, _c, (s - firstLen) / (1 - firstLen))!;
  }

  static Offset _round(double s) {
    const center = Offset(0.52, 0.50);
    const radius = 0.30;
    final angle = -0.22 * math.pi - s * 1.56 * math.pi;
    return Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (draw <= 0) return;

    final path = Path();
    for (int i = 0; i < _samples; i++) {
      final s = i / (_samples - 1);
      final p = Offset.lerp(_angular(s), _round(s), morph)!;
      final pt = Offset(p.dx * size.width, p.dy * size.height);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }

    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final drawn = metric.extractPath(0, metric.length * draw);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.05
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(drawn, stroke);

    // The drop of ink that leads the line while it is being drawn.
    if (draw < 1.0) {
      final tangent = metric.getTangentForOffset(metric.length * draw);
      if (tangent != null) {
        canvas.drawCircle(
          tangent.position,
          size.width * 0.045,
          Paint()..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LetterPainter old) =>
      old.draw != draw || old.morph != morph || old.color != color;
}
