import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'email_icon_actions.dart';
import 'priority_badge.dart';
import 'sender_avatar.dart';
import 'touch_target.dart';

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
    this.hasMore = false,
    this.pageSize = 50,
    this.onLoadMore,
    this.onBackToStack,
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
  final bool hasMore;
  final int pageSize;
  final VoidCallback? onLoadMore;
  final VoidCallback? onBackToStack;

  @override
  State<ListViewPanel> createState() => _ListViewPanelState();
}

class _ListViewPanelState extends State<ListViewPanel> {
  late final TextEditingController _searchController;
  bool _starredOnly = false;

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
    final filtered = widget.emails
        .where((e) => (!_starredOnly || e.isStarred) && _matches(e, normalized))
        .toList();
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

    void toggleAll() {
      HapticFeedback.selectionClick();
      if (allSelected) {
        widget.onClearSelection();
      } else {
        widget.onSetSelectedIds(filteredIds);
      }
    }

    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            // The search field also sends scroll notifications. Use only the
            // notifications of the list, which have a depth of 0. The start and
            // the end of a scroll can arrive during a layout, and a load cannot
            // start then.
            final isMove = notification is ScrollUpdateNotification ||
                notification is OverscrollNotification;
            if (widget.onNearBottom != null &&
                isMove &&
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
              (visibleSelected.isNotEmpty ? 136 : 32) +
                  MediaQuery.paddingOf(context).bottom,
            ),
            children: [
            Container(
              constraints: const BoxConstraints(minHeight: 44),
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
                        .where((e) =>
                            (!_starredOnly || e.isStarred) &&
                            _matches(e, nextNorm))
                        .map((e) => e.id)
                        .toSet();
                    final pruned = widget.selectedIds.intersection(nextVisible);
                    if (pruned.length != widget.selectedIds.length) {
                      widget.onSetSelectedIds(pruned);
                    }
                  }
                },
                textInputAction: TextInputAction.search,
                style: SiftorTypography.sans(size: 14, color: c.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  prefixIconConstraints:
                      const BoxConstraints(minWidth: 40, minHeight: 42),
                  suffixIconConstraints:
                      const BoxConstraints.tightFor(width: 44, height: 42),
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
                          tooltip: 'Clear search',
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

            if (_starredOnly) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: c.star.withValues(alpha: c.isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _starredOnly = false);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: c.star.withValues(alpha: 0.45),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: c.starText,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'STARRED ONLY',
                            style: SiftorTypography.mono(
                              size: 10,
                              weight: FontWeight.w600,
                              letterSpacing: 0.7,
                              color: c.starText,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.close_rounded,
                            size: 13,
                            color: c.starText,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],

            if (filtered.isNotEmpty)
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 18, bottom: 16),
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
                  ),
                  SiftorTextAction(
                    label: allSelected ? 'CLEAR ALL' : 'SELECT ALL',
                    inset: const EdgeInsets.fromLTRB(12, 18, 0, 16),
                    onTap: toggleAll,
                  ),
                ],
              )
            else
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
                      child: Icon(
                        _starredOnly
                            ? Icons.star_outline_rounded
                            : Icons.search_off_rounded,
                        color: c.textMuted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _starredOnly && normalized.isEmpty
                          ? 'No starred emails yet'
                          : 'No emails match your search',
                      style:
                          SiftorTypography.serif(size: 24, color: c.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _starredOnly && normalized.isEmpty
                          ? 'Swipe down on any card in Stack or tap a star icon to save important mail here.'
                          : 'Try searching by sender name, address, subject, or badge like Urgent or Newsletter.',
                      style:
                          SiftorTypography.sans(size: 13.5, color: c.textMuted),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (normalized.isNotEmpty || _starredOnly)
                          Material(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                if (_starredOnly) {
                                  setState(() => _starredOnly = false);
                                }
                                widget.onSearchQueryChange('');
                                widget.onClearSelection();
                              },
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 40),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 11,
                                  ),
                                  child: Center(
                                    widthFactor: 1,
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
                            ),
                          ),
                        if (!_starredOnly)
                          _ListRecoveryButton(
                            label: 'VIEW STARRED',
                            icon: Icons.star_outline_rounded,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _starredOnly = true);
                              widget.onSearchQueryChange('');
                              widget.onClearSelection();
                            },
                          ),
                        if (widget.onBackToStack != null)
                          _ListRecoveryButton(
                            label: 'BACK TO STACK',
                            icon: Icons.layers_outlined,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onBackToStack!();
                            },
                          ),
                      ],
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
                    children: [
                      Expanded(
                        child: Text(
                          '0${group.$1} / ${group.$2.toUpperCase()}',
                          style: SiftorTypography.mono(
                            size: 11,
                            weight: FontWeight.w600,
                            letterSpacing: 0.85,
                            color: c.textPrimary,
                          ),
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
                    Flexible(
                      child: Text(
                        'LOADING MORE FROM GMAIL...',
                        style: SiftorTypography.mono(
                          size: 10,
                          weight: FontWeight.w500,
                          letterSpacing: 0.8,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (widget.hasMore && widget.onLoadMore != null)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.border, width: 1),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Text(
                      'MORE UNREAD IN GMAIL',
                      style: SiftorTypography.mono(
                        size: 10,
                        weight: FontWeight.w500,
                        letterSpacing: 0.7,
                        color: c.textMuted,
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (widget.onBackToStack != null)
                          _ListRecoveryButton(
                            label: 'BACK TO STACK',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              widget.onBackToStack!();
                            },
                          ),
                        _ListRecoveryButton(
                          label: 'LOAD NEXT ${widget.pageSize}',
                          accent: true,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            widget.onLoadMore!();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
          ),
        ),

        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
            child: visibleSelected.isEmpty
                ? const SizedBox.shrink()
                : _BulkBar(
                    count: visibleSelected.length,
                    allSelected: allSelected,
                    onClear: widget.onClearSelection,
                    onToggleAll: toggleAll,
                    onAction: (action) =>
                        widget.onBulkAction(action, visibleSelected.toList()),
                  ),
          ),
        ),
      ],
    );
  }
}

class _BulkBar extends StatelessWidget {
  const _BulkBar({
    required this.count,
    required this.allSelected,
    required this.onClear,
    required this.onToggleAll,
    required this.onAction,
  });

  final int count;
  final bool allSelected;
  final VoidCallback onClear;
  final VoidCallback onToggleAll;
  final ValueChanged<TriageAction> onAction;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);

    Widget button(
      TriageAction action,
      String label,
      IconData icon, {
      required Color bg,
      required Color fg,
      required Color border,
    }) =>
        Expanded(
          child: _BulkButton(
            label: label,
            icon: icon,
            bg: bg,
            fg: fg,
            border: border,
            onTap: () {
              HapticFeedback.mediumImpact();
              onAction(action);
            },
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(4, 0, 16, 14),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SiftorIconButton(
                  tooltip: 'Clear selection',
                  size: 26,
                  radius: 6,
                  inset: const EdgeInsets.fromLTRB(12, 9, 6, 9),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onClear();
                  },
                  child: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: c.textMuted,
                  ),
                ),
                Expanded(
                  child: Text(
                    '$count SELECTED',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SiftorTypography.mono(
                      size: 11.5,
                      weight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: c.textPrimary,
                      tabular: true,
                    ),
                  ),
                ),
                SiftorTextAction(
                  label: allSelected ? 'CLEAR' : 'SELECT ALL',
                  size: 11,
                  inset: const EdgeInsets.fromLTRB(12, 15, 0, 15),
                  onTap: onToggleAll,
                ),
              ],
            ),
            Row(
              children: [
                const SizedBox(width: 12),
                button(
                  TriageAction.done,
                  'DONE',
                  Icons.check_rounded,
                  bg: c.done,
                  fg: c.isDark
                      ? SiftorColors.light.textPrimary
                      : SiftorColors.paperOffWhite,
                  border: c.done,
                ),
                const SizedBox(width: 6),
                button(
                  TriageAction.later,
                  'LATER',
                  Icons.schedule_rounded,
                  bg: c.later.withValues(alpha: 0.12),
                  fg: c.laterText,
                  border: c.later.withValues(alpha: 0.40),
                ),
                const SizedBox(width: 6),
                button(
                  TriageAction.trash,
                  'TRASH',
                  Icons.delete_outline_rounded,
                  bg: c.unsub.withValues(alpha: 0.12),
                  fg: c.unsubText,
                  border: c.unsub.withValues(alpha: 0.40),
                ),
                const SizedBox(width: 6),
                button(
                  TriageAction.unsub,
                  'UNSUB',
                  Icons.block_rounded,
                  bg: c.unsub.withValues(alpha: 0.12),
                  fg: c.unsubText,
                  border: c.unsub.withValues(alpha: 0.40),
                ),
              ],
            ),
          ],
        ),
      ),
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
          Semantics(
            button: true,
            selected: isSelected,
            label: 'Select ${email.senderName}',
            onTap: onToggleSelect,
            excludeSemantics: true,
            child: InkWell(
              onTap: onToggleSelect,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 6, 16),
                child: SenderAvatar(
                  email: email,
                  size: 36,
                  isSelected: isSelected,
                ),
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                // The touch areas of the two buttons fill the rest of the
                // right and bottom padding.
                padding: const EdgeInsets.fromLTRB(6, 14, 4, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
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
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              heightFactor: 1,
                              child: PriorityBadge(
                                priority: email.priority,
                                compact: true,
                              ),
                            ),
                          ),
                          EmailIconActions(
                            isStarred: email.isStarred,
                            onToggleStar: onToggleStar,
                            onTrash: onTrash,
                            isBoxed: false,
                          ),
                        ],
                      ),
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
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          // Four buttons share the row, so large text must shrink to fit.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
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
      ),
    );
  }
}

class _ListRecoveryButton extends StatelessWidget {
  const _ListRecoveryButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.accent = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final fg = accent ? SiftorColors.paperOffWhite : c.textPrimary;
    return Material(
      color: accent ? c.accent : c.surfaceDeep,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: accent ? c.accent : c.border,
              width: 1,
            ),
          ),
          child: Center(
            widthFactor: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: SiftorTypography.mono(
                    size: 10.5,
                    weight: FontWeight.w600,
                    letterSpacing: 0.5,
                    color: fg,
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
