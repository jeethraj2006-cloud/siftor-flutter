import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'link_launcher.dart';
import 'touch_target.dart';

class ToastBanner extends StatelessWidget {
  const ToastBanner({
    super.key,
    required this.toast,
    required this.onUndo,
  });

  final ToastMessage toast;
  final VoidCallback? onUndo;

  Future<void> _openUnsubLink(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    if (uri.scheme != 'https' && uri.scheme != 'mailto') return;
    await launchExternalUri(context, uri);
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    final (IconData? icon, Color iconColor) = switch (toast.tone) {
      ToastTone.done => (Icons.check_rounded, const Color(0xFF78C097)),
      ToastTone.later => (Icons.schedule_rounded, const Color(0xFFDCA852)),
      ToastTone.unsub => (Icons.block_rounded, const Color(0xFFE07868)),
      ToastTone.star => (Icons.star_rounded, const Color(0xFF6BA6E8)),
      ToastTone.neutral => (null, const Color(0xFF9C968B)),
    };

    final hasLink = toast.actionLabel != null &&
        toast.actionHref != null &&
        RegExp(r'^(https://|mailto:)', caseSensitive: false)
            .hasMatch(toast.actionHref!);

    final hasUndo = toast.canUndo && onUndo != null;

    final message = Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 9),
        ],
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                toast.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: SiftorTypography.sans(
                  size: 13,
                  height: 1.4,
                  weight: FontWeight.w500,
                  color: c.toastText,
                ),
              ),
            ),
          ),
        ),
      ],
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasLink)
          _ToastButton(
            label: toast.actionLabel!.toUpperCase(),
            icon: Icons.open_in_new_rounded,
            isIconLast: true,
            color: const Color(0xFFE07868),
            onTap: () => _openUnsubLink(context, toast.actionHref!),
          ),
        if (hasUndo)
          _ToastButton(
            label: 'UNDO',
            icon: Icons.undo_rounded,
            color: const Color(0xFFE05A2B),
            onTap: () {
              HapticFeedback.selectionClick();
              onUndo!();
            },
          ),
      ],
    );
    // Large text leaves no room for the message next to the buttons.
    final isStacked = (hasLink || hasUndo) &&
        MediaQuery.textScalerOf(context).scale(13) / 13 > 1.3;

    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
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
        child: isStacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [message, buttons],
              )
            : Row(children: [Expanded(child: message), buttons]),
      ),
    );
  }
}

class _ToastButton extends StatelessWidget {
  const _ToastButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.isIconLast = false,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool isIconLast;

  @override
  Widget build(BuildContext context) {
    final mark = Icon(icon, size: 13, color: color);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InsetInkWell(
          inset: const EdgeInsets.symmetric(vertical: 9),
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isIconLast) ...[mark, const SizedBox(width: 4)],
                Text(
                  label,
                  style: SiftorTypography.mono(
                    size: 10.5,
                    weight: FontWeight.w600,
                    color: color,
                  ),
                ),
                if (isIconLast) ...[const SizedBox(width: 4), mark],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
