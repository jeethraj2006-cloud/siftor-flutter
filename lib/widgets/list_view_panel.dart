import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'priority_badge.dart';

class ListViewPanel extends StatefulWidget {
  const ListViewPanel({
    super.key,
    required this.emails,
    required this.searchQuery,
    required this.onSearchQueryChange,
    required this.selectedIds,
    required this.onToggleSelect,
    required this.onSetSelectedIds,
    required this.onClearSelection,
    required this.onOpenInStack,
    required this.onBulkAction,
    this.onToggleStar,
    this.onTrash,
    this.onNearBottom,
    this.isLoadingMore = false,
  });

  final List<ScoredEmail> emails;
  final String searchQuery;
  final ValueChanged<String> onSearchQueryChange;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleSelect;
  final ValueChanged<Set<String>> onSetSelectedIds;
  final VoidCallback onClearSelection;
  final ValueChanged<ScoredEmail> onOpenInStack;
  final void Function(TriageAction action, List<String> targetIds) onBulkAction;
  final ValueChanged<ScoredEmail>? onToggleStar;
  final ValueChanged<ScoredEmail>? onTrash;
  final VoidCallback? onNearBottom;
  final bool isLoadingMore;

  @override
  State<ListViewPanel> createState() => _ListViewPanelState();
}

class _ListViewPanelState extends State<ListViewPanel> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant ListViewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _searchController.text) {
      _searchController.value = TextEditingValue(
        text: widget.searchQuery,
        selection: TextSelection.collapsed(offset: widget.searchQuery.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static bool _matches(ScoredEmail email, String query) {
    if (query.isEmpty) return true;
    return email.senderName.toLowerCase().contains(query) ||
        email.senderEmail.toLowerCase().contains(query) ||
        email.subject.toLowerCase().contains(query) ||
        email.body.toLowerCase().contains(query) ||
        email.priority.label.toLowerCase().contains(query);
  }

  static String _previewLine(String body) {
    return body
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final normalized = widget.searchQuery.trim().toLowerCase();
    final filtered = widget.emails.where((e) => _matches(e, normalized)).toList();
    final filteredIds = filtered.map((e) => e.id).toSet();
    final visibleSelected = widget.selectedIds.intersection(filteredIds);
    final allSelected =
        filtered.isNotEmpty && visibleSelected.length == filtered.length;

    const tierMeta = <int, (String, String)>{
      1: ('Priority', 'Humans, OTPs, flights & alerts'),
      2: ('General', 'Regular updates'),
      3: ('Low Priority', 'Newsletters & promos'),
    };

    final groups = <(int, String, String, List<ScoredEmail>)>[];
    for (final tier in const [1, 2, 3]) {
      final items = filtered.where((e) => e.priority.tier == tier).toList();
      if (items.isNotEmpty) {
        final meta = tierMeta[tier]!;
        groups.add((tier, meta.$1, meta.$2, items));
      }
    }

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            // The search field also sends scroll notifications. Use only the
            // notifications of the list, which have a depth of 0.
            if (widget.onNearBottom != null &&
                notification.depth == 0 &&
                notification.metrics.pixels >=
                    notification.metrics.maxScrollExtent - 400) {
              widget.onNearBottom!();
            }
            return false;
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              visibleSelected.isNotEmpty ? 136 : 32,
            ),
            children: [
            Container(
              height: 44,
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border, width: 1),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (next) {
                  widget.onSearchQueryChange(next);
                  if (widget.selectedIds.isNotEmpty) {
                    final nextNorm = next.trim().toLowerCase();
                    final nextVisible = widget.emails
                        .where((e) => _matches(e, nextNorm))
                        .map((e) => e.id)
                        .toSet();
                    final pruned = widget.selectedIds.intersection(nextVisible);
                    if (pruned.length != widget.selectedIds.length) {
                      widget.onSetSelectedIds(pruned);
                    }
                  }
                },
                style: SiftorTypography.sans(size: 14, color: c.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                  suffixIcon: widget.searchQuery.isNotEmpty
                      ? IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: c.textMuted,
                          ),
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            widget.onSearchQueryChange('');
                            widget.onClearSelection();
                          },
                        )
                      : null,
                  hintText: 'Search senders, subjects, or keywords...',
                  hintStyle:
                      SiftorTypography.sans(size: 13.5, color: c.textMuted),
                ),
              ),
            ),

            if (filtered.isNotEmpty) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      normalized.isNotEmpty
                          ? '${filtered.length} ${filtered.length == 1 ? 'MATCH' : 'MATCHES'}'
                          : 'TAP ROW TO TRIAGE · AVATAR SELECTS',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SiftorTypography.mono(
                        size: 10,
                        weight: FontWeight.w500,
                        letterSpacing: 0.65,
                        color: c.textMuted,
                        tabular: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      if (allSelected) {
                        widget.onClearSelection();
                      } else {
                        widget.onSetSelectedIds(filteredIds);
                      }
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        allSelected ? 'CLEAR ALL' : 'SELECT ALL',
                        style: SiftorTypography.mono(
                          size: 10.5,
                          weight: FontWeight.w600,
                          letterSpacing: 0.7,
                          color: c.accent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 12),

            if (filtered.isEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: c.surfaceDeep,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Icon(Icons.search_off_rounded, color: c.textMuted),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No emails match your search',
                      style:
                          SiftorTypography.serif(size: 24, color: c.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Try searching by sender name, address, subject, or badge like Urgent or Newsletter.',
                      style:
                          SiftorTypography.sans(size: 13.5, color: c.textMuted),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    Material(
                      color: c.accent,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          widget.onSearchQueryChange('');
                          widget.onClearSelection();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 11,
                          ),
                          child: Text(
                            'CLEAR SEARCH',
                            style: SiftorTypography.mono(
                              size: 11,
                              weight: FontWeight.w600,
                              color: SiftorColors.paperOffWhite,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final group in groups) ...[
                Container(
                  padding: const EdgeInsets.only(bottom: 6),
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: c.border, width: 1),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '0${group.$1} / ${group.$2.toUpperCase()}',
                        style: SiftorTypography.mono(
                          size: 11,
                          weight: FontWeight.w600,
                          letterSpacing: 0.85,
                          color: c.textPrimary,
                        ),
                      ),
                      Text(
                        '${group.$4.length}',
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
                        for (var i = 0; i < group.$4.length; i++) ...[
                          _ListEmailRow(
                            email: group.$4[i],
                            isSelected:
                                visibleSelected.contains(group.$4[i].id),
                            preview: _previewLine(group.$4[i].body),
                            onToggleSelect: () {
                              HapticFeedback.selectionClick();
                              widget.onToggleSelect(group.$4[i].id);
                            },
                            onOpen: () {
                              HapticFeedback.selectionClick();
                              widget.onOpenInStack(group.$4[i]);
                            },
                            onToggleStar: widget.onToggleStar != null
                                ? () => widget.onToggleStar!(group.$4[i])
                                : null,
                            onTrash: widget.onTrash != null
                                ? () => widget.onTrash!(group.$4[i])
                                : null,
                          ),
                          if (i < group.$4.length - 1)
                            Divider(height: 1, thickness: 1, color: c.border),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
              ],
            if (widget.isLoadingMore)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: c.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'LOADING MORE FROM GMAIL...',
                      style: SiftorTypography.mono(
                        size: 10,
                        weight: FontWeight.w500,
                        letterSpacing: 0.8,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          ),
        ),

        if (visibleSelected.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: c.surface.withValues(alpha: 0.96),
                border: Border(top: BorderSide(color: c.border, width: 1)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                widget.onClearSelection();
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: c.textMuted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${visibleSelected.length} SELECTED',
                              style: SiftorTypography.mono(
                                size: 11.5,
                                weight: FontWeight.w600,
                                letterSpacing: 0.8,
                                color: c.textPrimary,
                                tabular: true,
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (allSelected) {
                              widget.onClearSelection();
                            } else {
                              widget.onSetSelectedIds(filteredIds);
                            }
                          },
                          child: Text(
                            allSelected ? 'CLEAR' : 'SELECT ALL',
                            style: SiftorTypography.mono(
                              size: 11,
                              weight: FontWeight.w600,
                              letterSpacing: 0.8,
                              color: c.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _BulkButton(
                            label: 'DONE',
                            icon: Icons.check_rounded,
                            bg: c.isDark ? c.done : const Color(0xFF2E6F4E),
                            fg: c.isDark
                                ? const Color(0xFF181715)
                                : SiftorColors.paperOffWhite,
                            border: c.done,
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onBulkAction(
                                TriageAction.done,
                                visibleSelected.toList(),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BulkButton(
                            label: 'LATER',
                            icon: Icons.schedule_rounded,
                            bg: c.later.withValues(alpha: 0.12),
                            fg: c.laterText,
                            border: c.later.withValues(alpha: 0.40),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onBulkAction(
                                TriageAction.later,
                                visibleSelected.toList(),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BulkButton(
                            label: 'TRASH',
                            icon: Icons.delete_outline_rounded,
                            bg: c.unsub.withValues(alpha: 0.12),
                            fg: c.unsubText,
                            border: c.unsub.withValues(alpha: 0.40),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onBulkAction(
                                TriageAction.trash,
                                visibleSelected.toList(),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _BulkButton(
                            label: 'UNSUB',
                            icon: Icons.block_rounded,
                            bg: c.unsub.withValues(alpha: 0.12),
                            fg: c.unsubText,
                            border: c.unsub.withValues(alpha: 0.40),
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onBulkAction(
                                TriageAction.unsub,
                                visibleSelected.toList(),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ListEmailRow extends StatelessWidget {
  const _ListEmailRow({
    required this.email,
    required this.isSelected,
    required this.preview,
    required this.onToggleSelect,
    required this.onOpen,
    this.onToggleStar,
    this.onTrash,
  });

  final ScoredEmail email;
  final bool isSelected;
  final String preview;
  final VoidCallback onToggleSelect;
  final VoidCallback onOpen;
  final VoidCallback? onToggleStar;
  final VoidCallback? onTrash;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    return Container(
      color: isSelected
          ? c.accent.withValues(alpha: c.isDark ? 0.12 : 0.08)
          : Colors.transparent,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggleSelect,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 6, 16),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? c.accent : email.avatarColor,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected
                        ? c.accentHover
                        : c.isDark
                            ? Colors.white.withValues(alpha: 0.10)
                            : Colors.black.withValues(alpha: 0.10),
                  ),
                ),
                child: isSelected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 17,
                        color: SiftorColors.paperOffWhite,
                      )
                    : Text(
                        email.avatarInitials,
                        style: SiftorTypography.mono(
                          size: 11,
                          weight: FontWeight.w600,
                          letterSpacing: 0.3,
                          color: SiftorColors.paperOffWhite,
                        ),
                      ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                    const SizedBox(height: 2),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SiftorTypography.sans(
                        size: 12.5,
                        height: 1.4,
                        color: c.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: PriorityBadge(
                              priority: email.priority,
                              compact: true,
                            ),
                          ),
                        ),
                        if (onToggleStar != null)
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onToggleStar!();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                email.isStarred
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 18,
                                color: email.isStarred ? c.later : c.textMuted,
                              ),
                            ),
                          ),
                        if (onTrash != null) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onTrash!();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 17,
                                color: c.unsubText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BulkButton extends StatelessWidget {
  const _BulkButton({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.border,
    required this.onTap,
  });

  final String label;
  final IconData icon;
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
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: border, width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: SiftorTypography.mono(
                  size: 9.5,
                  weight: FontWeight.w600,
                  letterSpacing: 0.4,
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
