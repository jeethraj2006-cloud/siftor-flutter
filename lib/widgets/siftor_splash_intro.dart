import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen pure-Flutter brand intro using the exact Siftor logo asset:
/// 1. Enter (550ms): smooth left-to-right swipe wipe, subtle scale-in, and fade.
/// 2. Hold (1000ms): crisp static logo centered on `#141210` Espresso Dark.
/// 3. Exit (450ms): smooth wipe/fade-out and backdrop cross-fade into the app.
class SiftorSplashIntro extends StatefulWidget {
  const SiftorSplashIntro({
    super.key,
    required this.onFinished,
  });

  static const String logoAssetPath = 'assets/icon/siftor_logo_splash.png';

  final VoidCallback onFinished;

  @override
  State<SiftorSplashIntro> createState() => _SiftorSplashIntroState();
}

class _SiftorSplashIntroState extends State<SiftorSplashIntro>
    with SingleTickerProviderStateMixin {
  static const Color _bgColor = Color(0xFF141210);
  static const Duration _totalDuration = Duration(milliseconds: 2000);
  static const double _logoWidth = 118;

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

  static double _segment(double t, double start, double end) {
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return ((t - start) / (end - start)).clamp(0.0, 1.0);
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
        builder: (context, child) {
          final t = _controller.value;

          // Phase 1: Enter (0.000 -> 0.275, ~550ms)
          // Phase 2: Hold  (0.275 -> 0.775, 1000ms)
          // Phase 3: Exit  (0.775 -> 1.000, ~450ms)
          final enter = Curves.easeOutCubic.transform(_segment(t, 0.00, 0.275));
          final exit = Curves.easeInCubic.transform(_segment(t, 0.775, 0.96));

          final logoOpacity = (enter * (1.0 - exit)).clamp(0.0, 1.0);
          final logoScale = 0.90 + 0.10 * enter - 0.06 * exit;

          // Soft left-to-right feathered wipe window.
          // During Hold (0.275..0.775), the mask stays fully opaque across 0..1.
          final isEntering = t < 0.275;
          final isExiting = t > 0.775;

          final backdropOpacity =
              t <= 0.84 ? 1.0 : (1.0 - (t - 0.84) / 0.16).clamp(0.0, 1.0);

          Widget mark = child!;
          if (isEntering || isExiting) {
            final Gradient gradient;
            if (isEntering) {
              final edge = -0.22 + 1.44 * enter;
              gradient = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: const [Colors.white, Colors.white, Colors.transparent],
                stops: [
                  (edge - 0.18).clamp(0.0, 1.0),
                  edge.clamp(0.0, 1.0),
                  (edge + 0.18).clamp(0.0, 1.0),
                ],
              );
            } else {
              final edge = -0.22 + 1.44 * exit;
              gradient = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: const [Colors.transparent, Colors.transparent, Colors.white],
                stops: [
                  (edge - 0.18).clamp(0.0, 1.0),
                  edge.clamp(0.0, 1.0),
                  (edge + 0.18).clamp(0.0, 1.0),
                ],
              );
            }
            mark = ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => gradient.createShader(bounds),
              child: mark,
            );
          }

          return IgnorePointer(
            ignoring: backdropOpacity < 0.05,
            child: Opacity(
              opacity: backdropOpacity,
              child: Material(
                color: _bgColor,
                child: Center(
                  child: Opacity(
                    opacity: logoOpacity,
                    child: Transform.scale(
                      scale: logoScale,
                      child: mark,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        child: Image.asset(
          SiftorSplashIntro.logoAssetPath,
          width: _logoWidth,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          semanticLabel: 'Siftor',
        ),
      ),
    );
  }
}
