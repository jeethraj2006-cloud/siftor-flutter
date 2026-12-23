import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen pure-Flutter brand intro using the exact Siftor logo asset.
/// Waits for the logo image to be pre-cached and the first frame to render
/// before starting so the Enter animation is never lost during cold load:
/// 1. Enter (650ms): fade-in + left-to-right swipe wipe + scale-up (0.84 → 1.0).
/// 2. Hold (900ms): crisp static logo centered on `#141210` Espresso Dark.
/// 3. Exit (550ms): wipe/fade-out + scale-down (1.0 → 0.92) + subtle slide-up
///    while the backdrop cross-fades smoothly into the app underneath.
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
  static const int _enterMs = 650;
  static const int _holdMs = 900;
  static const int _exitMs = 550;
  static const int _totalMs = _enterMs + _holdMs + _exitMs; // 2100ms
  static const double _enterEnd = _enterMs / _totalMs;
  static const double _holdEnd = (_enterMs + _holdMs) / _totalMs;
  static const double _logoWidth = 118;

  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalMs),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          widget.onFinished();
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _prepareAndStart();
  }

  Future<void> _prepareAndStart() async {
    try {
      await precacheImage(
        const AssetImage(SiftorSplashIntro.logoAssetPath),
        context,
      );
    } catch (_) {
      // Never block app startup if image precaching fails unexpectedly.
    }
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _controller.status == AnimationStatus.dismissed) {
        _controller.forward();
      }
    });
    // Ensure a frame is scheduled right after precaching completes.
    WidgetsBinding.instance.ensureVisualUpdate();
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

          final enter =
              Curves.easeOutCubic.transform(_segment(t, 0.0, _enterEnd));
          final exit =
              Curves.easeInCubic.transform(_segment(t, _holdEnd, 0.96));

          final logoOpacity = (enter * (1.0 - exit)).clamp(0.0, 1.0);
          final logoScale = 0.84 + 0.16 * enter - 0.08 * exit;
          final logoOffset = Offset(
            -10.0 * (1.0 - enter),
            -14.0 * exit,
          );

          final isEntering = t < _enterEnd;
          final isExiting = t > _holdEnd;

          // Smooth backdrop fade across the tail of the exit phase (~420ms).
          final backdropOpacity =
              t <= 0.80 ? 1.0 : (1.0 - (t - 0.80) / 0.20).clamp(0.0, 1.0);

          Widget mark = child!;
          if (isEntering || isExiting) {
            final Gradient gradient;
            if (isEntering) {
              final edge = -0.18 + 1.36 * enter;
              gradient = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: const [Colors.white, Colors.white, Colors.transparent],
                stops: [
                  (edge - 0.16).clamp(0.0, 1.0),
                  edge.clamp(0.0, 1.0),
                  (edge + 0.16).clamp(0.0, 1.0),
                ],
              );
            } else {
              final edge = -0.18 + 1.36 * exit;
              gradient = LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: const [
                  Colors.transparent,
                  Colors.transparent,
                  Colors.white,
                ],
                stops: [
                  (edge - 0.16).clamp(0.0, 1.0),
                  edge.clamp(0.0, 1.0),
                  (edge + 0.16).clamp(0.0, 1.0),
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
                  child: Transform.translate(
                    offset: logoOffset,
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
