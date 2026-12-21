import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../config/studio_promos.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'priority_badge.dart';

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
          padding: const EdgeInsets.all(20),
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
                    'Swipe left on any email you want to revisit calmly—it will wait right here.',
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
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.inbox_outlined,
                              size: 16,
                              color: SiftorColors.paperOffWhite,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'BACK TO CARD STACK',
                              style: SiftorTypography.mono(
                                size: 11,
                                weight: FontWeight.w600,
                                color: SiftorColors.paperOffWhite,
                              ),
                            ),
                          ],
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
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border, width: 1)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SAVED FOR LATER',
                style: SiftorTypography.mono(
                  size: 11,
                  weight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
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
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: items[i].avatarColor,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            items[i].avatarInitials,
                            style: SiftorTypography.mono(
                              size: 11,
                              weight: FontWeight.w600,
                              letterSpacing: 0.3,
                              color: SiftorColors.paperOffWhite,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      items[i].senderName,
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
                                    items[i].timestamp.toUpperCase(),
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
                                items[i].subject,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SiftorTypography.serif(
                                  size: 21,
                                  height: 1.2,
                                  color: c.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                alignment: WrapAlignment.spaceBetween,
                                children: [
                                  PriorityBadge(
                                    priority: items[i].priority,
                                    compact: true,
                                  ),
                                  Row(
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
                                          onMoveToStack(items[i]);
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
                                          onArchive(items[i]);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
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
    );
  }
}
