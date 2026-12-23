import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/email_link_parser.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'link_launcher.dart';
import 'priority_badge.dart';

class PendingCardExit {
  const PendingCardExit({
    required this.emailId,
    required this.direction,
  });

  final String emailId;
  final TriageAction direction;
}

class SwipeCardDeck extends StatefulWidget {
  const SwipeCardDeck({
    super.key,
    required this.cards,
    required this.pendingExit,
    required this.onSwipeCommit,
    required this.onClearPendingExit,
    this.onOpenLink,
    this.onToggleStar,
    this.onTrash,
    this.onOpenAttachment,
    this.loadingAttachmentIds = const {},
  });

  final List<ScoredEmail> cards;
  final PendingCardExit? pendingExit;
  final void Function(ScoredEmail email, TriageAction action) onSwipeCommit;
  final VoidCallback onClearPendingExit;
  final Future<void> Function(Uri uri)? onOpenLink;
  final ValueChanged<ScoredEmail>? onToggleStar;
  final ValueChanged<ScoredEmail>? onTrash;
  final Future<void> Function(ScoredEmail email, EmailAttachment attachment)?
      onOpenAttachment;
  final Set<String> loadingAttachmentIds;

  @override
  State<SwipeCardDeck> createState() => _SwipeCardDeckState();
}

class _SwipeCardDeckState extends State<SwipeCardDeck>
    with SingleTickerProviderStateMixin {
  static const double _horizontalThreshold = 104.0;
  static const double _downThreshold = 98.0;

  late final AnimationController _animController;
  Animation<Offset>? _offsetAnim;

  Offset _dragOffset = Offset.zero;
  bool _isDragging = false;

  /// True after the top card changes during a drag. The rest of that drag must
  /// not swipe the new card.
  bool _ignoreDrag = false;
  bool _crossedThreshold = false;
  TriageAction? _exitDirection;
  String? _exitingEmailId;

  // Axis disambiguation so vertical scrolling never fights horizontal/down swipes
  bool _isAxisDown = false;
  final ScrollController _bodyScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(() {
        final anim = _offsetAnim;
        if (anim != null) {
          setState(() {
            _dragOffset = anim.value;
          });
        }
      });
  }

  @override
  void dispose() {
    _animController.dispose();
    _bodyScrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SwipeCardDeck oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldTopId = oldWidget.cards.isNotEmpty ? oldWidget.cards.first.id : null;
    final newTopId = widget.cards.isNotEmpty ? widget.cards.first.id : null;
    if (oldTopId != newTopId && _exitDirection == null) {
      _animController.stop();
      _ignoreDrag = _isDragging;
      _resetDragState();
      if (_bodyScrollController.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_bodyScrollController.hasClients) return;
          for (final pos in _bodyScrollController.positions) {
            if (pos.hasContentDimensions && pos.pixels != 0) {
              pos.jumpTo(0);
            }
          }
        });
      }
    }

    final pending = widget.pendingExit;
    if (pending != null && _exitDirection == null && widget.cards.isNotEmpty) {
      final top = widget.cards.first;
      if (top.id == pending.emailId) {
        _commitAnimatedExit(top, pending.direction);
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onClearPendingExit();
        });
      }
    }
  }

  void _resetDragState() {
    _dragOffset = Offset.zero;
    _isDragging = false;
    _crossedThreshold = false;
    _isAxisDown = false;
  }

  void _springBack() {
    if (_exitDirection != null) return;
    final start = _dragOffset;
    _isDragging = false;
    _crossedThreshold = false;
    _isAxisDown = false;
    _animController.duration = const Duration(milliseconds: 340);
    _offsetAnim = Tween<Offset>(begin: start, end: Offset.zero).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Cubic(0.22, 1.22, 0.36, 1.0),
      ),
    );
    _animController.forward(from: 0);
  }

  void _commitAnimatedExit(ScoredEmail email, TriageAction direction) {
    if (_exitDirection != null) return;
    HapticFeedback.mediumImpact();

    final size = MediaQuery.sizeOf(context);
    final target = switch (direction) {
      TriageAction.done => Offset(size.width * 1.35, 36),
      TriageAction.later => Offset(-size.width * 1.35, 36),
      TriageAction.unsub => Offset(0, size.height * 0.95),
      TriageAction.trash => Offset(0, size.height * 0.95),
      TriageAction.replied => Offset(size.width * 1.35, 36),
    };

    setState(() {
      _isDragging = false;
      _exitDirection = direction;
      _exitingEmailId = email.id;
    });

    _animController.duration = const Duration(milliseconds: 240);
    _offsetAnim = Tween<Offset>(begin: _dragOffset, end: target).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Cubic(0.32, 0.0, 0.67, 0.0),
      ),
    );

    _animController.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      final committedId = _exitingEmailId;
      setState(() {
        _exitDirection = null;
        _exitingEmailId = null;
        _resetDragState();
      });
      widget.onClearPendingExit();
      if (committedId == email.id) {
        widget.onSwipeCommit(email, direction);
      }
    });
  }

  void _updateDrag(Offset delta, {required bool downAxis}) {
    if (_exitDirection != null || _ignoreDrag) return;
    final nextX = downAxis ? _dragOffset.dx + delta.dx * 0.22 : _dragOffset.dx + delta.dx;
    final nextY = downAxis
        ? math.max(0.0, _dragOffset.dy + delta.dy)
        : _dragOffset.dy + delta.dy * 0.24;

    final crossed = nextX >= _horizontalThreshold ||
        nextX <= -_horizontalThreshold ||
        (downAxis && nextY >= _downThreshold);
    if (crossed && !_crossedThreshold) {
      _crossedThreshold = true;
      HapticFeedback.selectionClick();
    } else if (!crossed && _crossedThreshold) {
      _crossedThreshold = false;
    }

    setState(() {
      _isDragging = true;
      _isAxisDown = downAxis;
      _dragOffset = Offset(nextX, nextY);
    });
  }

  void _finishDrag(Velocity velocity, {required bool downAxis}) {
    if (_exitDirection != null || _ignoreDrag || widget.cards.isEmpty) return;
    final top = widget.cards.first;
    final vx = velocity.pixelsPerSecond.dx;
    final vy = velocity.pixelsPerSecond.dy;

    // A fast flick commits only in the drag direction. A flick back to
    // the center cancels the swipe.
    bool commits(double offset, double speed, double threshold, double flick) =>
        offset > 0 && (speed > flick || (offset >= threshold && speed > -flick));

    if (!downAxis && commits(_dragOffset.dx, vx, _horizontalThreshold, 780)) {
      _commitAnimatedExit(top, TriageAction.done);
    } else if (!downAxis &&
        commits(-_dragOffset.dx, -vx, _horizontalThreshold, 780)) {
      _commitAnimatedExit(top, TriageAction.later);
    } else if (downAxis && commits(_dragOffset.dy, vy, _downThreshold, 820)) {
      _commitAnimatedExit(top, TriageAction.unsub);
    } else {
      _springBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const SizedBox.shrink();

    final visible = widget.cards.take(3).toList();
    final rightProgress = _exitDirection == TriageAction.done
        ? 1.0
        : (_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0);
    final leftProgress = _exitDirection == TriageAction.later
        ? 1.0
        : (-_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0);
    final downProgress = _exitDirection == TriageAction.unsub
        ? 1.0
        : ((_dragOffset.dy - _dragOffset.dx.abs() * 0.4) / _downThreshold)
            .clamp(0.0, 1.0);

    final activeDragRatio = math
        .max(rightProgress, math.max(leftProgress, downProgress))
        .clamp(0.0, 1.0);

    final exitFade = _exitDirection != null
        ? (1.0 - _animController.value).clamp(0.0, 1.0)
        : 1.0;

    return Stack(
      clipBehavior: Clip.none,
      children: List.generate(visible.length, (reversedIndex) {
        final stackIndex = visible.length - 1 - reversedIndex;
        final email = visible[stackIndex];
        final isTop = stackIndex == 0;

        final peekScale = switch (stackIndex) {
          0 => 1.0,
          1 => 0.965 + activeDragRatio * 0.035,
          _ => 0.93 + activeDragRatio * 0.035,
        };
        final peekTranslateY = switch (stackIndex) {
          0 => 0.0,
          1 => 11.0 - activeDragRatio * 11.0,
          _ => 22.0 - activeDragRatio * 11.0,
        };
        final peekOpacity = switch (stackIndex) {
          0 => exitFade,
          1 => 0.8 + activeDragRatio * 0.2,
          _ => 0.5,
        };

        final cardOffset = isTop ? _dragOffset : Offset(0, peekTranslateY);
        final cardRotation = isTop
            ? (_exitDirection == TriageAction.done
                ? 0.26 * _animController.value
                : _exitDirection == TriageAction.later
                    ? -0.26 * _animController.value
                    : _exitDirection == TriageAction.unsub ||
                            _exitDirection == TriageAction.trash
                        ? 0.04 * _animController.value
                        : _dragOffset.dx * 0.00075)
            : 0.0;

        final card = _EmailCard(
          key: ValueKey(email.id),
          email: email,
          isTop: isTop,
          rightProgress: isTop ? rightProgress : 0,
          leftProgress: isTop ? leftProgress : 0,
          downProgress: isTop ? downProgress : 0,
          isTrashing: isTop && _exitDirection == TriageAction.trash,
          bodyScrollController: isTop ? _bodyScrollController : null,
          onOpenLink: widget.onOpenLink,
          onToggleStar: isTop && widget.onToggleStar != null
              ? () => widget.onToggleStar!(email)
              : null,
          onTrash: isTop && widget.onTrash != null
              ? () => widget.onTrash!(email)
              : null,
          onOpenAttachment: isTop && widget.onOpenAttachment != null
              ? (attachment) => widget.onOpenAttachment!(email, attachment)
              : null,
          loadingAttachmentIds:
              isTop ? widget.loadingAttachmentIds : const {},
          onHeaderVerticalDragStart: isTop
              ? (_) {
                  if (_exitDirection != null) return;
                  _animController.stop();
                  _ignoreDrag = false;
                  _isAxisDown = true;
                }
              : null,
          onHeaderVerticalDragUpdate: isTop
              ? (details) => _updateDrag(details.delta, downAxis: true)
              : null,
          onHeaderVerticalDragEnd: isTop
              ? (details) => _finishDrag(details.velocity, downAxis: true)
              : null,
          onHeaderVerticalDragCancel: isTop ? _springBack : null,
        );

        final transformed = Opacity(
          opacity: peekOpacity,
          child: Transform.translate(
            offset: cardOffset,
            child: Transform.rotate(
              angle: cardRotation,
              child: Transform.scale(
                scale: peekScale,
                alignment: Alignment.topCenter,
                child: card,
              ),
            ),
          ),
        );

        if (!isTop) {
          return Positioned.fill(
            child: IgnorePointer(child: transformed),
          );
        }

        return Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: (_) {
              if (_exitDirection != null) return;
              _animController.stop();
              _ignoreDrag = false;
              _isAxisDown = false;
            },
            onHorizontalDragUpdate: (details) =>
                _updateDrag(details.delta, downAxis: false),
            onHorizontalDragEnd: (details) =>
                _finishDrag(details.velocity, downAxis: false),
            onHorizontalDragCancel: () {
              if (!_isAxisDown && _isDragging) _springBack();
            },
            child: transformed,
          ),
        );
      }),
    );
  }
}

class _EmailCard extends StatelessWidget {
  const _EmailCard({
    super.key,
    required this.email,
    required this.isTop,
    required this.rightProgress,
    required this.leftProgress,
    required this.downProgress,
    this.isTrashing = false,
    this.bodyScrollController,
    this.onOpenLink,
    this.onToggleStar,
    this.onTrash,
    this.onOpenAttachment,
    this.loadingAttachmentIds = const {},
    this.onHeaderVerticalDragStart,
    this.onHeaderVerticalDragUpdate,
    this.onHeaderVerticalDragEnd,
    this.onHeaderVerticalDragCancel,
  });

  final ScoredEmail email;
  final bool isTop;
  final double rightProgress;
  final double leftProgress;
  final double downProgress;

  /// Trash and Unsub both move the card down, but they have different stamps.
  final bool isTrashing;
  final ScrollController? bodyScrollController;
  final Future<void> Function(Uri uri)? onOpenLink;
  final VoidCallback? onToggleStar;
  final VoidCallback? onTrash;
  final Future<void> Function(EmailAttachment attachment)? onOpenAttachment;
  final Set<String> loadingAttachmentIds;
  final GestureDragStartCallback? onHeaderVerticalDragStart;
  final GestureDragUpdateCallback? onHeaderVerticalDragUpdate;
  final GestureDragEndCallback? onHeaderVerticalDragEnd;
  final GestureDragCancelCallback? onHeaderVerticalDragCancel;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final paragraphs = <({int offset, String text})>[];
    var searchFrom = 0;
    for (final raw in email.body.split('\n\n')) {
      final rawStart = searchFrom;
      searchFrom += raw.length + 2;
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final leadingTrim = raw.indexOf(trimmed);
      paragraphs.add((offset: rawStart + leadingTrim, text: trimmed));
    }

    return Container(
      decoration: BoxDecoration(
        color: isTop ? c.surface : c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border, width: 1),
        boxShadow: isTop
            ? [
                BoxShadow(
                  color: c.isDark
                      ? Colors.black.withValues(alpha: 0.45)
                      : const Color(0xFF181715).withValues(alpha: 0.12),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                  spreadRadius: -12,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final header = GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: onHeaderVerticalDragStart,
                  onVerticalDragUpdate: onHeaderVerticalDragUpdate,
                  onVerticalDragEnd: onHeaderVerticalDragEnd,
                  onVerticalDragCancel: onHeaderVerticalDragCancel,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: email.avatarColor,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: c.isDark
                                      ? Colors.white.withValues(alpha: 0.12)
                                      : Colors.black.withValues(alpha: 0.10),
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                email.avatarInitials,
                                style: SiftorTypography.mono(
                                  size: 12,
                                  weight: FontWeight.w600,
                                  letterSpacing: 0.4,
                                  color: SiftorColors.paperOffWhite,
                                ),
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          email.senderName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SiftorTypography.sans(
                                            size: 14,
                                            weight: FontWeight.w600,
                                            height: 1.25,
                                            letterSpacing: -0.2,
                                            color: c.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        email.timestamp.toUpperCase(),
                                        style: SiftorTypography.mono(
                                          size: 10.5,
                                          weight: FontWeight.w500,
                                          letterSpacing: 0.8,
                                          color: c.textMuted,
                                          tabular: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    email.senderEmail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: SiftorTypography.mono(
                                      size: 11,
                                      weight: FontWeight.w400,
                                      letterSpacing: 0,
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
                                          ),
                                        ),
                                      ),
                                      if (onToggleStar != null)
                                        _CardHeaderIconButton(
                                          icon: email.isStarred
                                              ? Icons.star_rounded
                                              : Icons.star_outline_rounded,
                                          color: email.isStarred
                                              ? c.later
                                              : c.textMuted,
                                          tooltip: email.isStarred
                                              ? 'Remove star'
                                              : 'Star email',
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            onToggleStar!();
                                          },
                                        ),
                                      if (onTrash != null) ...[
                                        const SizedBox(width: 4),
                                        _CardHeaderIconButton(
                                          icon: Icons.delete_outline_rounded,
                                          color: c.unsubText,
                                          tooltip: 'Move to Trash',
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            onTrash!();
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          email.subject,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: SiftorTypography.serif(
                            size: 25,
                            height: 1.15,
                            letterSpacing: -0.25,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                final divider = Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  color: c.border,
                );

                final bodyContent = Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _EmailBodyContent(
                        email: email,
                        paragraphs: paragraphs,
                        onOpenLink: onOpenLink,
                      ),
                      if (email.attachments.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _AttachmentSection(
                          attachments: email.attachments,
                          loadingIds: loadingAttachmentIds,
                          onOpen: onOpenAttachment,
                        ),
                      ],
                    ],
                  ),
                );

                final footer = Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(top: BorderSide(color: c.border, width: 1)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child:
                            _HintText(text: 'LEFT: LATER', color: c.textMuted),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child:
                            _HintText(text: 'DOWN: UNSUB', color: c.textMuted),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child:
                            _HintText(text: 'RIGHT: DONE', color: c.textMuted),
                      ),
                    ],
                  ),
                );

                // On very short viewports, let header + body + footer scroll
                // together so fractional rounding never triggers a bottom overflow.
                if (constraints.maxHeight.isFinite &&
                    constraints.maxHeight < 340) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          controller: bodyScrollController,
                          physics: const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [header, divider, bodyContent],
                          ),
                        ),
                      ),
                      footer,
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    divider,
                    Expanded(
                      child: SingleChildScrollView(
                        controller: bodyScrollController,
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        child: bodyContent,
                      ),
                    ),
                    footer,
                  ],
                );
              },
            ),

            // Editorial tilted swipe overlay stamps
            if (isTop && rightProgress > 0.01)
              Positioned(
                top: 24,
                left: 22,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: rightProgress,
                    child: Transform.rotate(
                      angle: -0.14,
                      child: Transform.scale(
                        scale: 0.92 + rightProgress * 0.08,
                        child: _SwipeStamp(
                          label: 'DONE',
                          icon: Icons.check_rounded,
                          color: c.done,
                          bg: c.surface.withValues(alpha: 0.95),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            if (isTop && leftProgress > 0.01)
              Positioned(
                top: 24,
                right: 22,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: leftProgress,
                    child: Transform.rotate(
                      angle: 0.14,
                      child: Transform.scale(
                        scale: 0.92 + leftProgress * 0.08,
                        child: _SwipeStamp(
                          label: 'LATER',
                          icon: Icons.schedule_rounded,
                          color: c.later,
                          bg: c.surface.withValues(alpha: 0.95),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

            if (isTop && downProgress > 0.01)
              Positioned(
                bottom: 52,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Opacity(
                      opacity: downProgress,
                      child: Transform.scale(
                        scale: 0.92 + downProgress * 0.08,
                        child: _SwipeStamp(
                          label: isTrashing ? 'TRASH' : 'UNSUB',
                          icon: isTrashing
                              ? Icons.delete_outline_rounded
                              : Icons.block_rounded,
                          color: c.unsub,
                          bg: c.surface.withValues(alpha: 0.95),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmailBodyContent extends StatefulWidget {
  const _EmailBodyContent({
    required this.email,
    required this.paragraphs,
    this.onOpenLink,
  });

  final ScoredEmail email;
  final List<({int offset, String text})> paragraphs;
  final Future<void> Function(Uri uri)? onOpenLink;

  @override
  State<_EmailBodyContent> createState() => _EmailBodyContentState();
}

class _EmailBodyContentState extends State<_EmailBodyContent> {
  bool _showPlainText = false;

  @override
  void didUpdateWidget(covariant _EmailBodyContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.email.id != widget.email.id) {
      _showPlainText = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final hasHtml =
        widget.email.bodyHtml != null && widget.email.bodyHtml!.isNotEmpty;
    final canToggle = hasHtml && widget.paragraphs.isNotEmpty;

    final plainView = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < widget.paragraphs.length; i++) ...[
          _LinkedParagraph(
            text: widget.paragraphs[i].text,
            offset: widget.paragraphs[i].offset,
            htmlLinks: widget.email.bodyLinks,
            style: SiftorTypography.sans(
              size: 14.5,
              height: 1.66,
              color: c.textBody,
            ),
            linkStyle: SiftorTypography.sans(
              size: 14.5,
              height: 1.66,
              color: c.accentText,
            ).copyWith(
              decoration: TextDecoration.underline,
              decorationColor: c.accentText.withValues(alpha: 0.7),
            ),
            onOpenLink: widget.onOpenLink,
          ),
          if (i < widget.paragraphs.length - 1) const SizedBox(height: 12),
        ],
        if (widget.email.source == DataSourceMode.gmail &&
            !widget.email.isFullBodyLoaded) ...[
          const SizedBox(height: 14),
          Text(
            'LOADING FULL MESSAGE...',
            style: SiftorTypography.mono(
              size: 9.5,
              weight: FontWeight.w500,
              letterSpacing: 0.7,
              color: c.textMuted,
            ),
          ),
        ],
      ],
    );

    if (!hasHtml) return plainView;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canToggle)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _showPlainText = !_showPlainText);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.border, width: 1),
                    ),
                    child: Text(
                      _showPlainText ? 'VIEW HTML' : 'VIEW TEXT',
                      style: SiftorTypography.mono(
                        size: 9.5,
                        weight: FontWeight.w600,
                        letterSpacing: 0.7,
                        color: c.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (_showPlainText)
          plainView
        else
          _RichHtmlBody(
            html: widget.email.bodyHtml!,
            isDarkMode: c.isDark,
            borderColor: c.border,
            onOpenLink: widget.onOpenLink,
          ),
      ],
    );
  }
}

class _RichHtmlBody extends StatefulWidget {
  const _RichHtmlBody({
    required this.html,
    required this.isDarkMode,
    required this.borderColor,
    this.onOpenLink,
  });

  final String html;
  final bool isDarkMode;
  final Color borderColor;
  final Future<void> Function(Uri uri)? onOpenLink;

  @override
  State<_RichHtmlBody> createState() => _RichHtmlBodyState();
}

class _RichHtmlBodyState extends State<_RichHtmlBody> {
  late String _normalizedHtml;

  @override
  void initState() {
    super.initState();
    _normalizedHtml = normalizeEmailTables(widget.html);
  }

  @override
  void didUpdateWidget(covariant _RichHtmlBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      _normalizedHtml = normalizeEmailTables(widget.html);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = HtmlWidget(
      _normalizedHtml,
      textStyle: SiftorTypography.sans(
        size: 14,
        height: 1.55,
        color: SiftorColors.light.textBody,
      ),
      customStylesBuilder: (element) {
        switch (element.localName?.toLowerCase()) {
          case 'a':
            return const {
              'color': '#C84C21',
              'text-decoration': 'underline',
            };
          case 'img':
            return const {
              'max-width': '100%',
              'height': 'auto',
            };
          case 'table':
            return const {
              'width': '100%',
              'max-width': '100%',
            };
          default:
            return null;
        }
      },
      customWidgetBuilder: (element) {
        final isHiddenImage = element.localName?.toLowerCase() == 'img' &&
            !isDisplayableEmailImage(element.attributes);
        return isHiddenImage ? const SizedBox.shrink() : null;
      },
      onErrorBuilder: (context, element, error) => const SizedBox.shrink(),
      onTapUrl: (rawUrl) async {
        final uri = normalizeLaunchableUrl(rawUrl);
        if (uri == null) return false;
        return launchExternalUri(context, uri, onOpenLink: widget.onOpenLink);
      },
    );

    if (!widget.isDarkMode) return content;

    // Many HTML newsletters hardcode dark text or dark transparent-background
    // logos assuming a light sheet. Wrap them in Warm Paper inside Espresso Dark.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: SiftorColors.paperOffWhite,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: widget.borderColor, width: 1),
      ),
      child: content,
    );
  }
}

class _LinkedParagraph extends StatefulWidget {
  const _LinkedParagraph({
    required this.text,
    required this.offset,
    required this.htmlLinks,
    required this.style,
    required this.linkStyle,
    this.onOpenLink,
  });

  final String text;
  final int offset;
  final List<EmailBodyLink> htmlLinks;
  final TextStyle style;
  final TextStyle linkStyle;
  final Future<void> Function(Uri uri)? onOpenLink;

  @override
  State<_LinkedParagraph> createState() => _LinkedParagraphState();
}

class _LinkedParagraphState extends State<_LinkedParagraph> {
  late List<BodyTextSegment> _segments;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _rebuildSegments();
  }

  @override
  void didUpdateWidget(covariant _LinkedParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.offset != widget.offset ||
        oldWidget.htmlLinks != widget.htmlLinks ||
        oldWidget.onOpenLink != widget.onOpenLink) {
      _rebuildSegments();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildSegments() {
    _disposeRecognizers();
    _segments = parseBodySegments(
      widget.text,
      htmlLinks: widget.htmlLinks,
      offset: widget.offset,
    );
    for (final seg in _segments) {
      if (!seg.isLink) continue;
      final uri = normalizeLaunchableUrl(seg.url!);
      if (uri == null) continue;
      final recognizer = TapGestureRecognizer()
        ..onTap = () {
          _openUri(uri);
        };
      _recognizers.add(recognizer);
    }
  }

  Future<void> _openUri(Uri uri) async {
    await launchExternalUri(context, uri, onOpenLink: widget.onOpenLink);
  }

  @override
  Widget build(BuildContext context) {
    if (_recognizers.isEmpty) {
      return Text(widget.text, style: widget.style);
    }

    var recIndex = 0;
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final seg in _segments)
            seg.isLink && recIndex < _recognizers.length
                ? TextSpan(
                    text: seg.text,
                    style: widget.linkStyle,
                    recognizer: _recognizers[recIndex++],
                  )
                : TextSpan(text: seg.text),
        ],
      ),
    );
  }
}

class _AttachmentSection extends StatelessWidget {
  const _AttachmentSection({
    required this.attachments,
    required this.loadingIds,
    this.onOpen,
  });

  final List<EmailAttachment> attachments;
  final Set<String> loadingIds;
  final Future<void> Function(EmailAttachment attachment)? onOpen;

  static IconData _iconForMime(String mimeType, String filename) {
    final lowerMime = mimeType.toLowerCase();
    final lowerName = filename.toLowerCase();
    if (lowerMime == 'application/pdf' || lowerName.endsWith('.pdf')) {
      return Icons.picture_as_pdf_rounded;
    }
    if (lowerMime.startsWith('image/')) {
      return Icons.image_outlined;
    }
    if (lowerMime.contains('spreadsheet') ||
        lowerMime.contains('csv') ||
        lowerName.endsWith('.xlsx') ||
        lowerName.endsWith('.csv')) {
      return Icons.table_chart_outlined;
    }
    if (lowerMime.startsWith('text/') ||
        lowerMime.contains('document') ||
        lowerName.endsWith('.doc') ||
        lowerName.endsWith('.docx')) {
      return Icons.description_outlined;
    }
    return Icons.attach_file_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ATTACHMENTS · ${attachments.length}',
            style: SiftorTypography.mono(
              size: 10,
              weight: FontWeight.w600,
              letterSpacing: 0.85,
              color: c.textMuted,
              tabular: true,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final att in attachments)
                _AttachmentChip(
                  attachment: att,
                  icon: _iconForMime(att.mimeType, att.filename),
                  isLoading: loadingIds.contains(att.attachmentId),
                  onTap: onOpen == null || loadingIds.contains(att.attachmentId)
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          onOpen!(att);
                        },
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({
    required this.attachment,
    required this.icon,
    required this.isLoading,
    this.onTap,
  });

  final EmailAttachment attachment;
  final IconData icon;
  final bool isLoading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 260),
      child: Material(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isLoading)
                  SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.accent,
                    ),
                  )
                else
                  Icon(icon, size: 16, color: c.accentText),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    attachment.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SiftorTypography.sans(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                if (attachment.size > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    attachment.formattedSize,
                    style: SiftorTypography.mono(
                      size: 10,
                      weight: FontWeight.w500,
                      letterSpacing: 0.4,
                      color: c.textMuted,
                      tabular: true,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CardHeaderIconButton extends StatelessWidget {
  const _CardHeaderIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}

class _HintText extends StatelessWidget {
  const _HintText({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: SiftorTypography.mono(
        size: 9.5,
        weight: FontWeight.w500,
        letterSpacing: 0.75,
        color: color,
      ),
    );
  }
}

class _SwipeStamp extends StatelessWidget {
  const _SwipeStamp({
    required this.label,
    required this.icon,
    required this.color,
    required this.bg,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: SiftorTypography.mono(
              size: 13.5,
              weight: FontWeight.w600,
              letterSpacing: 1.5,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
