import 'package:material_ui/material_ui.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';

class PriorityBadge extends StatelessWidget {
  const PriorityBadge({
    super.key,
    required this.priority,
    this.compact = false,
  });

  final PriorityResult priority;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    final (Color border, Color bg, Color fg, IconData icon) = switch (priority.tone) {
      PriorityTone.human => (
          c.done.withValues(alpha: 0.30),
          c.done.withValues(alpha: c.isDark ? 0.10 : 0.08),
          c.doneText,
          Icons.mail_outline_rounded,
        ),
      PriorityTone.replied => (
          c.replied.withValues(alpha: 0.30),
          c.replied.withValues(alpha: c.isDark ? 0.10 : 0.08),
          c.repliedText,
          Icons.reply_rounded,
        ),
      PriorityTone.urgent => (
          c.urgent.withValues(alpha: 0.35),
          c.urgent.withValues(alpha: c.isDark ? 0.12 : 0.10),
          c.urgentText,
          Icons.error_outline_rounded,
        ),
      PriorityTone.important => (
          c.later.withValues(alpha: 0.35),
          c.later.withValues(alpha: c.isDark ? 0.12 : 0.10),
          c.laterText,
          Icons.notifications_active_outlined,
        ),
      PriorityTone.general => (
          c.isDark ? const Color(0xFF3E3932) : c.border,
          c.surfaceDeep,
          c.generalText,
          Icons.inbox_outlined,
        ),
      PriorityTone.newsletter => (
          c.border,
          Colors.transparent,
          c.textMuted,
          Icons.newspaper_outlined,
        ),
      PriorityTone.promo => (
          c.border,
          Colors.transparent,
          c.textMuted,
          Icons.local_offer_outlined,
        ),
      PriorityTone.muted => (
          c.border,
          Colors.transparent,
          c.textMuted,
          Icons.volume_off_outlined,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              priority.label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SiftorTypography.mono(
                size: compact ? 10 : 10.5,
                weight: FontWeight.w500,
                letterSpacing: 0.85,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
