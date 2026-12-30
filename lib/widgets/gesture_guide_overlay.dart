import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/siftor_theme.dart';

/// Full-screen blurred one-time gesture guide shown strictly after connecting a
/// brand-new Gmail account for the first time (never on silent restore or repeat
/// launches). Fades in smoothly over 1.2s and stays until the user taps "Got it".
class GestureGuideOverlay extends StatefulWidget {
  const GestureGuideOverlay({
    super.key,
    required this.onDismiss,
  });

  final VoidCallback onDismiss;

  @override
  State<GestureGuideOverlay> createState() => _GestureGuideOverlayState();
}

class _GestureGuideOverlayState extends State<GestureGuideOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _fade = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _scale = Tween<double>(begin: 0.96, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.15, 1.0, curve: Curves.easeOutCubic),
      ),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final rows = <(IconData, Color, String, String)>[
      (
        Icons.arrow_forward_rounded,
        c.done,
        'Swipe Right',
        'Done · Mark as Read',
      ),
      (
        Icons.arrow_back_rounded,
        c.unsub,
        'Swipe Left',
        'Trash (with Undo)',
      ),
      (
        Icons.arrow_downward_rounded,
        c.star,
        'Swipe Down',
        'Star & Mark Read',
      ),
      (
        Icons.block_rounded,
        c.unsub,
        'UNSUB button',
        'Unsubscribe / Mute sender',
      ),
      (
        Icons.reply_rounded,
        c.accent,
        'Reply button',
        'Quick Compose / Voice Reply',
      ),
    ];

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => Opacity(
        opacity: _fade.value,
        child: Stack(
          fit: StackFit.expand,
          children: [
            BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: 12 * _fade.value,
                sigmaY: 12 * _fade.value,
              ),
              child: ColoredBox(
                color: c.isDark
                    ? Colors.black.withValues(alpha: 0.56)
                    : const Color(0xFF181715).withValues(alpha: 0.42),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Transform.scale(
                      scale: _scale.value,
                      child: Material(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.border, width: 1),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: c.isDark ? 0.55 : 0.22,
                                ),
                                blurRadius: 32,
                                offset: const Offset(0, 14),
                                spreadRadius: -8,
                              ),
                            ],
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'GESTURE GUIDE',
                                style: SiftorTypography.mono(
                                  size: 10,
                                  weight: FontWeight.w600,
                                  letterSpacing: 1.0,
                                  color: c.accentText,
                                ),
                              ),
                              const SizedBox(height: 6),
                              RichText(
                                text: TextSpan(
                                  style: SiftorTypography.serif(
                                    size: 32,
                                    height: 1.08,
                                    letterSpacing: -0.3,
                                    color: c.textPrimary,
                                  ),
                                  children: [
                                    const TextSpan(text: 'How to '),
                                    TextSpan(
                                      text: 'sift',
                                      style: SiftorTypography.serif(
                                        size: 32,
                                        height: 1.08,
                                        letterSpacing: -0.3,
                                        style: FontStyle.italic,
                                        color: c.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Every swipe syncs directly with your Gmail inbox.',
                                style: SiftorTypography.sans(
                                  size: 13,
                                  height: 1.45,
                                  color: c.textMuted,
                                ),
                              ),
                              const SizedBox(height: 18),
                              Divider(height: 1, thickness: 1, color: c.border),
                              const SizedBox(height: 16),
                              for (var i = 0; i < rows.length; i++) ...[
                                Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: rows[i].$2.withValues(
                                              alpha: c.isDark ? 0.16 : 0.11,
                                            ),
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(
                                          color: rows[i].$2.withValues(
                                                alpha: 0.42,
                                              ),
                                          width: 1,
                                        ),
                                      ),
                                      child: Icon(
                                        rows[i].$1,
                                        size: 18,
                                        color: rows[i].$2,
                                      ),
                                    ),
                                    const SizedBox(width: 13),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            rows[i].$3,
                                            style: SiftorTypography.sans(
                                              size: 13.5,
                                              weight: FontWeight.w600,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            rows[i].$4,
                                            style: SiftorTypography.sans(
                                              size: 12.5,
                                              color: c.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (i < rows.length - 1)
                                  const SizedBox(height: 13),
                              ],
                              const SizedBox(height: 22),
                              SizedBox(
                                height: 46,
                                child: Material(
                                  color: c.accent,
                                  borderRadius: BorderRadius.circular(8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      widget.onDismiss();
                                    },
                                    child: Center(
                                      child: Text(
                                        'Got it',
                                        style: SiftorTypography.sans(
                                          size: 14,
                                          weight: FontWeight.w600,
                                          color: SiftorColors.paperOffWhite,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
