import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../config/studio_promos.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'priority_badge.dart';
import 'sender_avatar.dart';
import 'touch_target.dart';

class SavedLaterView extends StatelessWidget {
  const SavedLaterView({
    super.key,
    required this.items,
    required this.onMoveToStack,
    required this.onArchive,
    required this.onBackToStack,
  });

  final List<ScoredEmail> items;
  final ValueChanged<ScoredEmail> onMoveToStack;
  final ValueChanged<ScoredEmail> onArchive;
  final VoidCallback onBackToStack;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final studioFooterUri = getStudioFooterUri();

    if (items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.paddingOf(context).bottom,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border, width: 1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.later.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.later.withValues(alpha: 0.35)),
                    ),
                    child: Icon(Icons.schedule_rounded, color: c.laterText),
                  ),
                  const SizedBox(height: 18),
                  RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                      style: SiftorTypography.serif(
                        size: 31,
                        height: 1.12,
                        color: c.textPrimary,
                      ),
                      children: [
                        const TextSpan(text: 'Nothing saved for '),
                        TextSpan(
                          text: 'later.',
                          style: SiftorTypography.serif(
                            size: 31,
                            height: 1.12,
                            style: FontStyle.italic,
                            color: c.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Swipe left on any email you want to revisit calmly. It will wait right here.',
                    textAlign: TextAlign.center,
                    style: SiftorTypography.sans(
                      size: 13.5,
                      height: 1.5,
                      color: c.textMuted,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Material(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onBackToStack();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: const SiftorButtonLabel(
                          icon: Icons.inbox_outlined,
                          label: 'BACK TO CARD STACK',
                          color: SiftorColors.paperOffWhite,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border, width: 1)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'SAVED FOR LATER',
                  style: SiftorTypography.mono(
                    size: 11,
                    weight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${items.length} ${items.length == 1 ? 'EMAIL' : 'EMAILS'}',
                style: SiftorTypography.mono(
                  size: 11,
                  color: c.textMuted,
                  tabular: true,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border, width: 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  _SavedRow(
                    email: items[i],
                    onMoveToStack: () => onMoveToStack(items[i]),
                    onArchive: () => onArchive(items[i]),
                  ),
                  if (i < items.length - 1)
                    Divider(height: 1, thickness: 1, color: c.border),
                ],
              ],
            ),
          ),
        ),
        // Slot C: Subtle single-line studio attribution link below the last item
        if (studioFooterUri != null) ...[
          const SizedBox(height: 16),
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () {
                HapticFeedback.selectionClick();
                openStudioPromoUri(studioFooterUri);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  'BUILT BY SIFTOR STUDIO →',
                  style: SiftorTypography.mono(
                    size: 10.5,
                    weight: FontWeight.w500,
                    letterSpacing: 0.8,
                    color: c.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SavedRow extends StatelessWidget {
  const _SavedRow({
    required this.email,
    required this.onMoveToStack,
    required this.onArchive,
  });

  final ScoredEmail email;
  final VoidCallback onMoveToStack;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final badge = Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: PriorityBadge(priority: email.priority, compact: true),
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MiniActionBtn(
          icon: Icons.north_east_rounded,
          label: 'STACK',
          bg: c.surfaceDeep,
          fg: c.textPrimary,
          border: c.border,
          onTap: () {
            HapticFeedback.selectionClick();
            onMoveToStack();
          },
        ),
        const SizedBox(width: 8),
        _MiniActionBtn(
          icon: Icons.check_rounded,
          label: 'DONE',
          bg: c.done.withValues(alpha: 0.12),
          fg: c.doneText,
          border: c.done.withValues(alpha: 0.35),
          onTap: () {
            HapticFeedback.mediumImpact();
            onArchive();
          },
        ),
      ],
    );

    return Padding(
      // The touch areas of the buttons fill the rest of the bottom padding.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SenderAvatar(email: email, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            email.senderName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftorTypography.sans(
                              size: 12,
                              weight: FontWeight.w600,
                              color: c.textMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          email.timestamp.toUpperCase(),
                          style: SiftorTypography.mono(
                            size: 10.5,
                            color: c.textMuted,
                            tabular: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      email.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SiftorTypography.serif(
                        size: 21,
                        height: 1.2,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, constraints) {
              // The longest badge and the buttons need this width. If there is
              // less, each row uses two lines, so that the rows look the same.
              final textScale =
                  MediaQuery.textScalerOf(context).scale(10) / 10;
              if (constraints.maxWidth >= 292 + 140 * (textScale - 1)) {
                return Row(
                  children: [
                    Expanded(child: badge),
                    const SizedBox(width: 8),
                    buttons,
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 6),
                  badge,
                  Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: buttons,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MiniActionBtn extends StatelessWidget {
  const _MiniActionBtn({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
    required this.border,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final Color border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InsetInkWell(
            inset: const EdgeInsets.symmetric(vertical: 6),
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Ink(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border, width: 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: SiftorTypography.mono(
                      size: 10,
                      weight: FontWeight.w600,
                      letterSpacing: 0.7,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
