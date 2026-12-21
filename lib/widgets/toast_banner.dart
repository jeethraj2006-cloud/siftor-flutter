import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';

class ToastBanner extends StatelessWidget {
  const ToastBanner({
    super.key,
    required this.toast,
    required this.onUndo,
  });

  final ToastMessage toast;
  final VoidCallback? onUndo;

  Future<void> _openUnsubLink(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    if (uri.scheme != 'https' && uri.scheme != 'mailto') return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    final (IconData? icon, Color iconColor) = switch (toast.tone) {
      ToastTone.done => (Icons.check_rounded, const Color(0xFF78C097)),
      ToastTone.later => (Icons.schedule_rounded, const Color(0xFFDCA852)),
      ToastTone.unsub => (Icons.block_rounded, const Color(0xFFE07868)),
      ToastTone.neutral => (null, const Color(0xFF9C968B)),
    };

    final hasLink = toast.actionLabel != null &&
        toast.actionHref != null &&
        (toast.actionHref!.startsWith('https://') ||
            toast.actionHref!.startsWith('mailto:'));

    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: c.toastBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.toastBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Text(
                toast.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SiftorTypography.sans(
                  size: 13,
                  weight: FontWeight.w500,
                  color: c.toastText,
                ),
              ),
            ),
            if (hasLink)
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => _openUnsubLink(toast.actionHref!),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        toast.actionLabel!.toUpperCase(),
                        style: SiftorTypography.mono(
                          size: 10,
                          weight: FontWeight.w600,
                          color: const Color(0xFFE07868),
                        ),
                      ),
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.open_in_new_rounded,
                        size: 11,
                        color: Color(0xFFE07868),
                      ),
                    ],
                  ),
                ),
              ),
            if (toast.canUndo && onUndo != null)
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onUndo!();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.undo_rounded,
                        size: 13,
                        color: Color(0xFFE05A2B),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'UNDO',
                        style: SiftorTypography.mono(
                          size: 10.5,
                          weight: FontWeight.w600,
                          color: const Color(0xFFE05A2B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
