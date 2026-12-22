import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../config/studio_promos.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';

class InboxZeroView extends StatelessWidget {
  const InboxZeroView({
    super.key,
    required this.sourceMode,
    required this.emailsCleared,
    required this.newslettersMuted,
    required this.estimatedMinutesSaved,
    required this.savedCount,
    required this.onReloadDemo,
    required this.onRefreshGmail,
    required this.onOpenSaved,
    this.onUndo,
  });

  final DataSourceMode sourceMode;
  final int emailsCleared;
  final int newslettersMuted;
  final int estimatedMinutesSaved;
  final int savedCount;
  final VoidCallback onReloadDemo;
  final VoidCallback onRefreshGmail;
  final VoidCallback onOpenSaved;

  /// Restores the last action. If this is null, the view has no Undo button.
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final isGmail = sourceMode == DataSourceMode.gmail;
    final visibleStudioApps = getVisibleStudioApps();
    final featuredStudioApp =
        visibleStudioApps.isNotEmpty ? visibleStudioApps.first : null;

    final cardContent = Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 38),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: c.done.withValues(alpha: c.isDark ? 0.12 : 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: c.done.withValues(alpha: 0.35)),
                  ),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 28,
                    color: c.done,
                  ),
                ),
                const SizedBox(height: 18),
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: SiftorTypography.serif(
                      size: 46,
                      height: 1.05,
                      letterSpacing: -0.6,
                      color: c.textPrimary,
                    ),
                    children: [
                      const TextSpan(text: 'Inbox '),
                      TextSpan(
                        text: 'Zero.',
                        style: SiftorTypography.serif(
                          size: 46,
                          height: 1.05,
                          letterSpacing: -0.6,
                          style: FontStyle.italic,
                          color: c.accent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isGmail
                      ? 'You handled every unread email in your Gmail inbox.'
                      : 'Every message in your deck has been triaged locally—nothing left hanging.',
                  textAlign: TextAlign.center,
                  style: SiftorTypography.sans(
                    size: 13.5,
                    height: 1.5,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 28),

                // Architectural 3-column hairline stat grid
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: c.surfaceDeep.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.border, width: 1),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatCell(
                            value: '$emailsCleared',
                            label: 'CLEARED',
                            color: c.textPrimary,
                          ),
                        ),
                        VerticalDivider(width: 1, thickness: 1, color: c.border),
                        Expanded(
                          child: _StatCell(
                            value: '$newslettersMuted',
                            label: 'MUTED',
                            color: c.unsub,
                          ),
                        ),
                        VerticalDivider(width: 1, thickness: 1, color: c.border),
                        Expanded(
                          child: _StatCell(
                            value: '${estimatedMinutesSaved}m',
                            label: 'SAVED',
                            color: c.done,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: Material(
                    color: c.accent,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        if (isGmail) {
                          onRefreshGmail();
                        } else {
                          onReloadDemo();
                        }
                      },
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.refresh_rounded,
                            size: 16,
                            color: SiftorColors.paperOffWhite,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isGmail
                                ? 'REFRESH GMAIL INBOX'
                                : 'RELOAD DEMO INBOX',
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

                if (onUndo != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: c.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        onUndo!();
                      },
                      icon: Icon(
                        Icons.undo_rounded,
                        size: 15,
                        color: c.textMuted,
                      ),
                      label: Text(
                        'UNDO LAST ACTION',
                        style: SiftorTypography.mono(
                          size: 10.5,
                          weight: FontWeight.w600,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ),
                ],

                if (savedCount > 0) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 42,
                    child: Material(
                      color: c.later.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onOpenSaved();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: c.later.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 15,
                                color: c.laterText,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'REVIEW $savedCount SAVED FOR LATER',
                                style: SiftorTypography.mono(
                                  size: 10.5,
                                  weight: FontWeight.w600,
                                  color: c.laterText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cardContent,
              if (featuredStudioApp != null) ...[
                const SizedBox(height: 14),
                // Slot A: Quiet editorial studio card strictly below stats and reload action
                Material(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      openStudioPromoUri(featuredStudioApp.safeUri);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'MORE FROM THE STUDIO',
                                      style: SiftorTypography.mono(
                                        size: 10,
                                        weight: FontWeight.w500,
                                        letterSpacing: 0.8,
                                        color: c.textMuted,
                                      ),
                                    ),
                                    if (featuredStudioApp.badge != null &&
                                        featuredStudioApp.badge!.isNotEmpty)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: c.accent.withValues(alpha: 0.10),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(
                                            color: c.accent.withValues(alpha: 0.35),
                                          ),
                                        ),
                                        child: Text(
                                          featuredStudioApp.badge!.toUpperCase(),
                                          style: SiftorTypography.mono(
                                            size: 9,
                                            weight: FontWeight.w600,
                                            letterSpacing: 0.7,
                                            color: c.accentText,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  featuredStudioApp.name,
                                  style: SiftorTypography.serif(
                                    size: 23,
                                    height: 1.15,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  featuredStudioApp.tagline,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SiftorTypography.sans(
                                    size: 12,
                                    color: c.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Container(
                            width: 32,
                            height: 32,
                            margin: const EdgeInsets.only(top: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: c.border, width: 1),
                            ),
                            child: Icon(
                              Icons.north_east_rounded,
                              size: 16,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: SiftorTypography.serif(
            size: 30,
            height: 1.0,
            color: color,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          label,
          style: SiftorTypography.mono(
            size: 9.5,
            letterSpacing: 0.85,
            color: c.textMuted,
          ),
        ),
      ],
    );
  }
}
