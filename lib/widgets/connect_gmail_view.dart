import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/siftor_theme.dart';
import 'privacy_trust_card.dart';

/// Clean full-screen Gmail sign-in gate shown whenever no Gmail account is
/// connected (after silent session restore has checked for an existing session).
class ConnectGmailView extends StatelessWidget {
  const ConnectGmailView({
    super.key,
    required this.isConnecting,
    required this.errorMessage,
    required this.onConnect,
  });

  final bool isConnecting;
  final String? errorMessage;
  final VoidCallback onConnect;

  static const List<(IconData, String)> _bullets = [
    (
      Icons.lock_outline_rounded,
      "Direct phone-to-Gmail connection — zero middleman servers.",
    ),
    (
      Icons.memory_rounded,
      'Human-first sorting runs 100% locally on your device.',
    ),
    (
      Icons.visibility_off_outlined,
      'No tracking, no ads, no AI training on your inbox.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          24,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 30, 24, 26),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 68,
                    height: 68,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141210),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: c.isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : c.border,
                        width: 1,
                      ),
                    ),
                    child: Image.asset(
                      'assets/icon/siftor_logo_splash.png',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      semanticLabel: 'Siftor logo',
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: SiftorTypography.serif(
                      size: 36,
                      height: 1.08,
                      letterSpacing: -0.35,
                      color: c.textPrimary,
                    ),
                    children: [
                      const TextSpan(text: 'Connect '),
                      TextSpan(
                        text: 'Gmail',
                        style: SiftorTypography.serif(
                          size: 36,
                          height: 1.08,
                          letterSpacing: -0.35,
                          style: FontStyle.italic,
                          color: c.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Sign in directly with Google to triage your inbox with zero servers.',
                  textAlign: TextAlign.center,
                  style: SiftorTypography.sans(
                    size: 13.5,
                    height: 1.5,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 20),
                Divider(height: 1, thickness: 1, color: c.border),
                const SizedBox(height: 18),
                for (var i = 0; i < _bullets.length; i++) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        margin: const EdgeInsets.only(top: 1),
                        decoration: BoxDecoration(
                          color: c.surfaceDeep,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.border),
                        ),
                        child: Icon(
                          _bullets[i].$1,
                          size: 15,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _bullets[i].$2,
                          style: SiftorTypography.sans(
                            size: 13,
                            height: 1.48,
                            color: c.textBody,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (i < _bullets.length - 1) const SizedBox(height: 12),
                ],
                if (errorMessage != null && errorMessage!.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.unsub.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: c.unsub.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      errorMessage!,
                      style: SiftorTypography.sans(
                        size: 12,
                        height: 1.4,
                        color: c.unsubText,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  height: 48,
                  child: Material(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: isConnecting
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onConnect();
                            },
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: c.isDark
                                ? const Color(0xFF4A443C)
                                : c.border,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: isConnecting
                              ? [
                                  const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Color(0xFF6B6860),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(
                                      'Connecting Gmail...',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SiftorTypography.sans(
                                        size: 14,
                                        weight: FontWeight.w600,
                                        color: const Color(0xFF181715),
                                      ),
                                    ),
                                  ),
                                ]
                              : [
                                  const GoogleLogoMark(size: 18),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Connect Gmail',
                                    style: SiftorTypography.sans(
                                      size: 14,
                                      weight: FontWeight.w600,
                                      color: const Color(0xFF181715),
                                    ),
                                  ),
                                ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'TOKEN KEPT IN MEMORY ONLY',
                  textAlign: TextAlign.center,
                  style: SiftorTypography.mono(
                    size: 9.5,
                    letterSpacing: 0.65,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
