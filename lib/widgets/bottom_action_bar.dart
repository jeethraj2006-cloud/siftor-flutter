import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';

class BottomActionBar extends StatelessWidget {
  const BottomActionBar({
    super.key,
    required this.canUndo,
    required this.hasActiveCard,
    required this.onUndo,
    required this.onAction,
    required this.onOpenVoiceReply,
    this.voiceEnabled = true,
  });

  final bool canUndo;
  final bool hasActiveCard;
  final VoidCallback onUndo;
  final void Function(TriageAction action) onAction;
  final void Function(bool autoRecord) onOpenVoiceReply;
  final bool voiceEnabled;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Undo button
        _SquareActionButton(
          icon: Icons.undo_rounded,
          iconSize: 19,
          color: c.textMuted,
          borderColor: c.border,
          backgroundColor: c.surface,
          enabled: canUndo,
          tooltip: 'Undo last swipe',
          onTap: () {
            HapticFeedback.selectionClick();
            onUndo();
          },
        ),

        // Left: Save for Later (amber)
        _SquareActionButton(
          icon: Icons.schedule_rounded,
          iconSize: 20,
          color: c.laterText,
          borderColor: c.later.withValues(alpha: 0.38),
          backgroundColor: c.surface,
          enabled: hasActiveCard,
          tooltip: 'Save for later',
          onTap: () {
            HapticFeedback.selectionClick();
            onAction(TriageAction.later);
          },
        ),

        // Center: Reply (#E05A2B accent). Shows a mic only when voice is available.
        Tooltip(
          message: voiceEnabled ? 'Tap to reply or hold to record' : 'Reply',
          child: Opacity(
            opacity: hasActiveCard ? 1.0 : 0.40,
            child: Material(
              color: c.accent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: hasActiveCard
                    ? () {
                        HapticFeedback.selectionClick();
                        onOpenVoiceReply(false);
                      }
                    : null,
                onLongPress: hasActiveCard && voiceEnabled
                    ? () {
                        HapticFeedback.mediumImpact();
                        onOpenVoiceReply(true);
                      }
                    : null,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.accentHover, width: 1),
                  ),
                  child: Icon(
                    voiceEnabled ? Icons.mic_none_rounded : Icons.reply_rounded,
                    size: 25,
                    color: SiftorColors.paperOffWhite,
                  ),
                ),
              ),
            ),
          ),
        ),

        // Right: Done / Mark as Read (green)
        _SquareActionButton(
          icon: Icons.check_rounded,
          iconSize: 22,
          color: c.doneText,
          borderColor: c.done.withValues(alpha: 0.38),
          backgroundColor: c.surface,
          enabled: hasActiveCard,
          tooltip: 'Done · Mark as Read',
          onTap: () {
            HapticFeedback.selectionClick();
            onAction(TriageAction.done);
          },
        ),

        // Down: Unsubscribe (red)
        _SquareActionButton(
          icon: Icons.block_rounded,
          iconSize: 19,
          color: c.unsubText,
          borderColor: c.unsub.withValues(alpha: 0.38),
          backgroundColor: c.surface,
          enabled: hasActiveCard,
          tooltip: 'Unsubscribe / Mute sender',
          onTap: () {
            HapticFeedback.selectionClick();
            onAction(TriageAction.unsub);
          },
        ),
      ],
    );
  }
}

class _SquareActionButton extends StatelessWidget {
  const _SquareActionButton({
    required this.icon,
    required this.iconSize,
    required this.color,
    required this.borderColor,
    required this.backgroundColor,
    required this.enabled,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final double iconSize;
  final Color color;
  final Color borderColor;
  final Color backgroundColor;
  final bool enabled;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: Material(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: enabled ? onTap : null,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: 1),
              ),
              child: Icon(icon, size: iconSize, color: color),
            ),
          ),
        ),
      ),
    );
  }
}
