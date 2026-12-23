import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/siftor_theme.dart';
import 'touch_target.dart';

/// The star and trash buttons of an email. [isBoxed] gives each one a border.
class EmailIconActions extends StatelessWidget {
  const EmailIconActions({
    super.key,
    required this.isStarred,
    required this.onToggleStar,
    required this.onTrash,
    required this.isBoxed,
  });

  final bool isStarred;
  final VoidCallback? onToggleStar;
  final VoidCallback? onTrash;
  final bool isBoxed;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    Widget button(
      IconData icon,
      Color color,
      String tooltip,
      VoidCallback onTap,
    ) =>
        SiftorIconButton(
          tooltip: tooltip,
          size: isBoxed ? 30 : 26,
          radius: 6,
          inset: isBoxed
              ? const EdgeInsets.fromLTRB(10, 9, 0, 9)
              : const EdgeInsets.symmetric(horizontal: 7, vertical: 9),
          borderColor: isBoxed ? c.border : null,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Icon(icon, size: isBoxed ? 16 : 18, color: color),
        );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onToggleStar != null)
          button(
            isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
            isStarred ? c.later : c.textMuted,
            isStarred ? 'Remove star' : 'Star email',
            onToggleStar!,
          ),
        if (onTrash != null)
          button(
            Icons.delete_outline_rounded,
            c.unsubText,
            'Move to Trash',
            onTrash!,
          ),
      ],
    );
  }
}
