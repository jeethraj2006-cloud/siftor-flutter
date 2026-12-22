import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/siftor_theme.dart';

/// Minimal editorial loading screen featuring the official Siftor mark,
/// a subtle sweeping burnt-orange arc ring, and a gentle breathing pulse.
class SiftorLoadingView extends StatefulWidget {
  const SiftorLoadingView({
    super.key,
    this.statusLabel = 'SIFTING INBOX...',
    this.subtitle = 'Sorting human mail first on your device',
  });

  final String statusLabel;
  final String subtitle;

  @override
  State<SiftorLoadingView> createState() => _SiftorLoadingViewState();
}

class _SiftorLoadingViewState extends State<SiftorLoadingView>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    )..repeat();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    )..repeat(reverse: true);

    _pulseScale = Tween<double>(begin: 0.96, end: 1.03).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _spinController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 112,
              height: 112,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  AnimatedBuilder(
                    animation: _spinController,
                    builder: (_, _) => CustomPaint(
                      size: const Size.square(112),
                      painter: _OrbitArcPainter(
                        progress: _spinController.value,
                        trackColor: c.border.withValues(alpha: c.isDark ? 0.55 : 0.9),
                        arcColor: c.accent,
                      ),
                    ),
                  ),
                  ScaleTransition(
                    scale: _pulseScale,
                    child: Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1C1A17),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(
                          color: c.isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : c.border,
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black
                                .withValues(alpha: c.isDark ? 0.42 : 0.14),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                            spreadRadius: -6,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/icon/siftor_icon.png',
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.inbox_rounded,
                            color: c.accent,
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              widget.statusLabel,
              style: SiftorTypography.mono(
                size: 11,
                weight: FontWeight.w600,
                letterSpacing: 1.6,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: SiftorTypography.sans(
                size: 12.5,
                color: c.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrbitArcPainter extends CustomPainter {
  const _OrbitArcPainter({
    required this.progress,
    required this.trackColor,
    required this.arcColor,
  });

  final double progress;
  final Color trackColor;
  final Color arcColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, radius, trackPaint);

    final startAngle = progress * math.pi * 2 - math.pi / 2;
    const sweepAngle = math.pi * 0.62;

    final arcPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [
          arcColor.withValues(alpha: 0.0),
          arcColor.withValues(alpha: 0.45),
          arcColor,
        ],
        stops: const [0.0, 0.22, 0.34],
        transform: GradientRotation(startAngle),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweepAngle, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _OrbitArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.arcColor != arcColor;
}
