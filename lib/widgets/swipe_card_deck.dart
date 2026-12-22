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
import 'sender_avatar.dart';
import 'touch_target.dart';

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

  /// The next two cards show below the top card. They need this much height.
  static const double peekExtent = 18;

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

  /// Each card is this much lower and smaller than the card in front of it.
  static const double _peekStep = SwipeCardDeck.peekExtent / 2;
  static const double _peekShrink = 0.035;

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

  /// The side where each card left. Undo brings the card back from that side.
  final Map<String, TriageAction> _exits = {};

  // Axis disambiguation so vertical scrolling never fights horizontal/down swipes
  bool _isAxisDown = false;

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
      final exit = _exits.remove(newTopId);
      if (exit != null && widget.cards.any((e) => e.id == oldTopId)) {
        _animateReturn(exit);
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

  Offset _exitTarget(TriageAction direction) {
    final size = MediaQuery.sizeOf(context);
    return switch (direction) {
      TriageAction.done => Offset(size.width * 1.35, 36),
      TriageAction.later => Offset(-size.width * 1.35, 36),
      TriageAction.unsub => Offset(0, size.height * 0.95),
      TriageAction.trash => Offset(0, size.height * 0.95),
      TriageAction.replied => Offset(size.width * 1.35, 36),
    };
  }

  void _animateReturn(TriageAction direction) {
    _animController.duration = const Duration(milliseconds: 320);
    _offsetAnim = Tween<Offset>(
      begin: _exitTarget(direction),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward(from: 0);
  }

  void _commitAnimatedExit(ScoredEmail email, TriageAction direction) {
    if (_exitDirection != null) return;
    HapticFeedback.mediumImpact();

    final target = _exitTarget(direction);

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
        _exits[email.id] = direction;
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
    final rightDrag = (_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0);
    final leftDrag = (-_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0);
    final downDrag =
        ((_dragOffset.dy - _dragOffset.dx.abs() * 0.4) / _downThreshold)
            .clamp(0.0, 1.0);

    // The cards behind follow the card itself, not the stamp. Thus they do not
    // jump when a button starts the exit.
    final lift = math.max(rightDrag, math.max(leftDrag, downDrag));

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var index = visible.length - 1; index >= 0; index--)
          _buildCard(
            visible[index],
            isTop: index == 0,
            depth: index == 0 ? 0 : index - lift,
            rightProgress: _exitDirection == TriageAction.done ? 1 : rightDrag,
            leftProgress: _exitDirection == TriageAction.later ? 1 : leftDrag,
            downProgress: _exitDirection == TriageAction.unsub ||
                    _exitDirection == TriageAction.trash
                ? 1
                : downDrag,
          ),
      ],
    );
  }

  /// [depth] is 0 at the front of the stack and increases toward the back.
  ///
  /// The key and the same widgets at each depth keep the state of a card when
  /// it moves up. The card does not parse its HTML again after each swipe.
  Widget _buildCard(
    ScoredEmail email, {
    required bool isTop,
    required double depth,
    required double rightProgress,
    required double leftProgress,
    required double downProgress,
  }) {
    final rotation = switch (_exitDirection) {
      _ when !isTop => 0.0,
      null => _dragOffset.dx * 0.00075,
      TriageAction.later => -0.26 * _animController.value,
      TriageAction.unsub || TriageAction.trash => 0.04 * _animController.value,
      _ => 0.26 * _animController.value,
    };

    return Positioned.fill(
      key: ValueKey(email.id),
      child: IgnorePointer(
        ignoring: !isTop,
        child: ExcludeSemantics(
          excluding: !isTop,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: isTop
                ? (_) {
                    if (_exitDirection != null) return;
                    _animController.stop();
                    _ignoreDrag = false;
                    _isAxisDown = false;
                  }
                : null,
            onHorizontalDragUpdate: isTop
                ? (details) => _updateDrag(details.delta, downAxis: false)
                : null,
            onHorizontalDragEnd: isTop
                ? (details) => _finishDrag(details.velocity, downAxis: false)
                : null,
            onHorizontalDragCancel: isTop
                ? () {
                    if (!_isAxisDown && _isDragging) _springBack();
                  }
                : null,
            child: Opacity(
              opacity: isTop && _exitDirection != null
                  ? 1.0 - _animController.value
                  : 1.0,
              child: Transform.translate(
                offset: isTop ? _dragOffset : Offset(0, depth * _peekStep),
                child: Transform.rotate(
                  angle: rotation,
                  child: Transform.scale(
                    scale: 1 - depth * _peekShrink,
                    alignment: Alignment.bottomCenter,
                    child: _FadeIn(
                      child: _EmailCard(
                        email: email,
                        isTop: isTop,
                        depth: depth,
                        rightProgress: isTop ? rightProgress : 0,
                        leftProgress: isTop ? leftProgress : 0,
                        downProgress: isTop ? downProgress : 0,
                        isTrashing: _exitDirection == TriageAction.trash,
                        onOpenLink: widget.onOpenLink,
                        onToggleStar: isTop && widget.onToggleStar != null
                            ? () => widget.onToggleStar!(email)
                            : null,
                        onTrash: isTop && widget.onTrash != null
                            ? () => widget.onTrash!(email)
                            : null,
                        onOpenAttachment: isTop &&
                                widget.onOpenAttachment != null
                            ? (attachment) =>
                                widget.onOpenAttachment!(email, attachment)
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
                            ? (details) =>
                                _updateDrag(details.delta, downAxis: true)
                            : null,
                        onHeaderVerticalDragEnd: isTop
                            ? (details) =>
                                _finishDrag(details.velocity, downAxis: true)
                            : null,
                        onHeaderVerticalDragCancel: isTop ? _springBack : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fades in its child one time, when the child first appears.
class _FadeIn extends StatelessWidget {
  const _FadeIn({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 180),
      builder: (_, opacity, child) => Opacity(opacity: opacity, child: child),
      child: child,
    );
  }
}

class _EmailCard extends StatelessWidget {
  const _EmailCard({
    required this.email,
    required this.isTop,
    required this.depth,
    required this.rightProgress,
    required this.leftProgress,
    required this.downProgress,
    this.isTrashing = false,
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
  final double depth;
  final double rightProgress;
  final double leftProgress;
  final double downProgress;

  /// Trash and Unsub both move the card down, but they have different stamps.
  final bool isTrashing;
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
      // A tint shows the depth. A transparent card would show the text of the
      // card behind it.
      foregroundDecoration: BoxDecoration(
        color: c.background.withValues(alpha: depth * 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      decoration: BoxDecoration(
        color: c.surface,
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
                // A short screen or large text leaves little room below the
                // header. Then the full card scrolls, and a drag down on the
                // header scrolls too. It does not swipe the card.
                final textScale =
                    MediaQuery.textScalerOf(context).scale(14) / 14;
                final isCompact =
                    constraints.maxHeight < 340 + 160 * (textScale - 1);

                final header = GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart:
                      isCompact ? null : onHeaderVerticalDragStart,
                  onVerticalDragUpdate:
                      isCompact ? null : onHeaderVerticalDragUpdate,
                  onVerticalDragEnd: isCompact ? null : onHeaderVerticalDragEnd,
                  onVerticalDragCancel:
                      isCompact ? null : onHeaderVerticalDragCancel,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SenderAvatar(email: email),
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
                                  // The height is the same on each card, with or
                                  // without the buttons. It includes their touch
                                  // area.
                                  SizedBox(
                                    height: 48,
                                    child: Row(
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
                                            label: email.isStarred
                                                ? 'Remove star'
                                                : 'Star email',
                                            onTap: onToggleStar!,
                                          ),
                                        if (onTrash != null)
                                          _CardHeaderIconButton(
                                            icon: Icons.delete_outline_rounded,
                                            color: c.unsubText,
                                            label: 'Move to Trash',
                                            onTap: onTrash!,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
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
                  // The action bar gives screen readers the same actions.
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const _SwipeHint(
                          icon: Icons.arrow_back_rounded,
                          label: 'LATER',
                        ),
                        if (!isCompact)
                          const _SwipeHint(
                            icon: Icons.arrow_downward_rounded,
                            label: 'UNSUB',
                          ),
                        const _SwipeHint(
                          icon: Icons.arrow_forward_rounded,
                          label: 'DONE',
                          isIconLast: true,
                        ),
                      ],
                    ),
                  ),
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          primary: false,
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
                        primary: false,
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
            if (rightProgress > 0.01)
              Positioned(
                top: 24,
                left: 22,
                child: _SwipeStamp(
                  label: 'DONE',
                  icon: Icons.check_rounded,
                  color: c.done,
                  progress: rightProgress,
                  angle: -0.14,
                ),
              ),

            if (leftProgress > 0.01)
              Positioned(
                top: 24,
                right: 22,
                child: _SwipeStamp(
                  label: 'LATER',
                  icon: Icons.schedule_rounded,
                  color: c.later,
                  progress: leftProgress,
                  angle: 0.14,
                ),
              ),

            // This stamp is also at the top. The action bar covers the bottom of
            // the card when the card moves down.
            if (downProgress > 0.01)
              Positioned(
                top: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: _SwipeStamp(
                    label: isTrashing ? 'TRASH' : 'UNSUB',
                    icon: isTrashing
                        ? Icons.delete_outline_rounded
                        : Icons.block_rounded,
                    color: c.unsub,
                    progress: downProgress,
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
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _FadeIn(
      child: SiftorIconButton(
        label: label,
        size: 30,
        radius: 6,
        inset: const EdgeInsets.fromLTRB(10, 9, 0, 9),
        borderColor: SiftorColors.of(context).border,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

class _SwipeHint extends StatelessWidget {
  const _SwipeHint({
    required this.icon,
    required this.label,
    this.isIconLast = false,
  });

  final IconData icon;
  final String label;
  final bool isIconLast;

  @override
  Widget build(BuildContext context) {
    final color = SiftorColors.of(context).textMuted;
    final arrow = Icon(icon, size: 12, color: color);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isIconLast) ...[arrow, const SizedBox(width: 5)],
        Text(
          label,
          style: SiftorTypography.mono(
            size: 9.5,
            weight: FontWeight.w500,
            letterSpacing: 0.75,
            color: color,
          ),
        ),
        if (isIconLast) ...[const SizedBox(width: 5), arrow],
      ],
    );
  }
}

class _SwipeStamp extends StatelessWidget {
  const _SwipeStamp({
    required this.label,
    required this.icon,
    required this.color,
    required this.progress,
    this.angle = 0,
  });

  final String label;
  final IconData icon;
  final Color color;

  /// From 0 to 1. The swipe commits at 1.
  final double progress;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: Curves.easeOutCubic.transform(progress),
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: 0.92 + progress * 0.08,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: SiftorColors.of(context).surface,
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
            ),
          ),
        ),
      ),
    );
  }
}
