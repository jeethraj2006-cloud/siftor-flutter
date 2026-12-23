import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen pure-Flutter brand intro that plays on cold launch:
/// 1. Draw In (550ms): cream `S` ribbon draws along its path, followed by the
///    burnt-orange swipe arrow and popping corner dot.
/// 2. Hold (1000ms): completed mark rests cleanly on Espresso Dark (`#141210`).
/// 3. Draw Out (450ms): dot shrinks, arrow & ribbon erase forward from the tail,
///    and the backdrop cross-fades smoothly into the app underneath.
class SiftorSplashIntro extends StatefulWidget {
  const SiftorSplashIntro({
    super.key,
    required this.onFinished,
  });

  final VoidCallback onFinished;

  @override
  State<SiftorSplashIntro> createState() => _SiftorSplashIntroState();
}

class _SiftorSplashIntroState extends State<SiftorSplashIntro>
    with SingleTickerProviderStateMixin {
  static const Color _bgColor = Color(0xFF141210);
  static const Duration _totalDuration = Duration(milliseconds: 2000);

  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _totalDuration,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.onFinished();
        }
      });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: _bgColor,
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          // Fade the dark backdrop out during the final ~280ms so the app
          // underneath cross-fades cleanly with zero jump cut.
          final backdropOpacity =
              t <= 0.86 ? 1.0 : (1.0 - (t - 0.86) / 0.14).clamp(0.0, 1.0);

          return IgnorePointer(
            ignoring: backdropOpacity < 0.05,
            child: Opacity(
              opacity: backdropOpacity,
              child: Material(
                color: _bgColor,
                child: Center(
                  child: SizedBox(
                    width: 156,
                    height: 156,
                    child: CustomPaint(
                      painter: _SiftorLogoIntroPainter(progress: t),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SiftorLogoIntroPainter extends CustomPainter {
  const _SiftorLogoIntroPainter({required this.progress});

  final double progress;

  static const Color _bgColor = Color(0xFF141210);
  static const Color _cream = Color(0xFFF5EFE6);
  static const Color _orange = Color(0xFFE85D2A);

  // Normalized 0..1 interval helper.
  static double _segment(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return ((t - start) / (end - start)).clamp(0.0, 1.0);
  }

  static Path _slicePath(Path source, double startFrac, double endFrac) {
    if (endFrac <= startFrac) return Path();
    final out = Path();
    for (final metric in source.computeMetrics()) {
      final len = metric.length;
      if (len <= 0) continue;
      out.addPath(
        metric.extractPath(len * startFrac, len * endFrac),
        Offset.zero,
      );
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Work in a clean 160x160 coordinate space matching the Siftor mark.
    final scale = math.min(size.width, size.height) / 160.0;
    canvas.save();
    canvas.scale(scale, scale);

    final t = progress;

    // Phase 1: Draw In (0.000 -> 0.275, ~550ms)
    // Phase 2: Hold    (0.275 -> 0.775, 1000ms)
    // Phase 3: Draw Out(0.775 -> 1.000, ~450ms)
    final ribbonIn =
        Curves.easeOutCubic.transform(_segment(t, 0.00, 0.20));
    final ribbonOut =
        Curves.easeInCubic.transform(_segment(t, 0.79, 0.96));

    final cardIn = Curves.easeOutCubic.transform(_segment(t, 0.06, 0.22));
    final cardOut = Curves.easeInCubic.transform(_segment(t, 0.78, 0.93));
    final cardAlpha = (cardIn * (1.0 - cardOut)).clamp(0.0, 1.0);

    final arrowIn = Curves.easeOutCubic.transform(_segment(t, 0.11, 0.25));
    final arrowOut = Curves.easeInCubic.transform(_segment(t, 0.78, 0.92));

    final headIn = Curves.easeOutCubic.transform(_segment(t, 0.20, 0.26));
    final headOut = Curves.easeInCubic.transform(_segment(t, 0.775, 0.85));
    final headAlpha = (headIn * (1.0 - headOut)).clamp(0.0, 1.0);

    final dotIn = Curves.easeOutBack.transform(_segment(t, 0.20, 0.275));
    final dotOut = Curves.easeInCubic.transform(_segment(t, 0.775, 0.84));
    final dotScale = (dotIn * (1.0 - dotOut)).clamp(0.0, 1.25);

    // Subtle zoom-out on draw-out for a silky exit into the card deck.
    if (t > 0.775) {
      final exitScale = 1.0 - 0.06 * Curves.easeIn.transform(_segment(t, 0.775, 1.0));
      canvas.translate(80, 80);
      canvas.scale(exitScale, exitScale);
      canvas.translate(-80, -80);
    }

    // 1. Cream S-shaped continuous ribbon (drawn via PathMetric.extractPath).
    final ribbonPath = Path()
      ..moveTo(116, 30)
      ..cubicTo(62, 22, 42, 42, 54, 62)
      ..cubicTo(68, 84, 114, 78, 108, 106)
      ..cubicTo(103, 128, 72, 134, 44, 126);

    final visibleRibbon = _slicePath(ribbonPath, ribbonOut, ribbonIn);
    if (ribbonIn > ribbonOut) {
      final ribbonPaint = Paint()
        ..color = _cream
        ..style = PaintingStyle.stroke
        ..strokeWidth = 30
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(visibleRibbon, ribbonPaint);
    }

    // 2. Crisp tilted envelope card caps (top-right and bottom-left) forming
    //    the exact Siftor S-envelope silhouette.
    if (cardAlpha > 0.01) {
      final creamCardPaint = Paint()
        ..color = _cream.withValues(alpha: cardAlpha)
        ..style = PaintingStyle.fill;
      final creasePaint = Paint()
        ..color = _bgColor.withValues(alpha: cardAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round;

      // Top card (slightly tilted up-right)
      canvas.save();
      canvas.translate(93, 39);
      canvas.rotate(-0.17);
      final topRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-36, -22, 72, 44),
        const Radius.circular(8),
      );
      canvas.drawRRect(topRect, creamCardPaint);
      // Crease separating top card from the upper ribbon bend
      canvas.drawLine(
        const Offset(-29, 22),
        const Offset(26, 22),
        creasePaint,
      );
      canvas.restore();

      // Bottom card (slightly tilted up-right)
      canvas.save();
      canvas.translate(67, 121);
      canvas.rotate(-0.17);
      final bottomRect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-36, -22, 72, 44),
        const Radius.circular(8),
      );
      canvas.drawRRect(bottomRect, creamCardPaint);
      // Subtle crease separating lower ribbon bend from bottom card
      canvas.drawLine(
        const Offset(-26, -22),
        const Offset(29, -22),
        creasePaint,
      );
      canvas.restore();
    }

    // 3. Burnt-orange curved swipe arrow sweeping left-to-right across the top card.
    final arrowPath = Path()
      ..moveTo(47, 74)
      ..cubicTo(39, 54, 58, 39, 98, 40);

    final visibleArrow = _slicePath(arrowPath, arrowOut, arrowIn);
    if (arrowIn > arrowOut) {
      final arrowPaint = Paint()
        ..color = _orange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(visibleArrow, arrowPaint);
    }

    if (headAlpha > 0.01) {
      final headPath = Path()
        ..moveTo(86, 31)
        ..lineTo(100, 40)
        ..lineTo(86, 49);
      final headPaint = Paint()
        ..color = _orange.withValues(alpha: headAlpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(headPath, headPaint);
    }

    // 4. Burnt-orange notification dot popping in at the top-right corner of the top card.
    if (dotScale > 0.01) {
      canvas.save();
      canvas.translate(93, 39);
      canvas.rotate(-0.17);
      final dotPaint = Paint()
        ..color = _orange
        ..style = PaintingStyle.fill;
      canvas.drawCircle(const Offset(24, -10.5), 5.6 * dotScale, dotPaint);
      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SiftorLogoIntroPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
