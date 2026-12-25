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

/// How near a card is to each exit, from 0 to 1.
typedef _SwipeProgress = ({double right, double left, double down});

class SwipeCardDeck extends StatefulWidget {
  const SwipeCardDeck({
    super.key,
    required this.cards,
    required this.pendingExit,
    this.undoneExit,
    required this.onSwipeCommit,
    required this.onClearPendingExit,
    this.onOpenLink,
    this.onUnsub,
    this.onOpenAttachment,
    this.loadingAttachmentIds = const {},
  });

  /// The next two cards show below the top card. They need this much height.
  static const double peekExtent = 18;

  final List<ScoredEmail> cards;
  final PendingCardExit? pendingExit;

  /// The exit that Undo reverses. When its card appears on top, the card slides
  /// back in from the side where it left.
  final PendingCardExit? undoneExit;
  final void Function(ScoredEmail email, TriageAction action) onSwipeCommit;
  final VoidCallback onClearPendingExit;
  final Future<void> Function(Uri uri)? onOpenLink;
  final ValueChanged<ScoredEmail>? onUnsub;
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

  /// The exit that the top card reverses while it slides back in.
  TriageAction? _returnDirection;
  bool _hasScreenSize = false;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The slide needs the screen size, and initState cannot read it.
    if (!_hasScreenSize) _startReturn();
    _hasScreenSize = true;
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
      _startReturn();
    }

    final pending = widget.pendingExit;
    if (pending != null && _exitDirection == null && widget.cards.isNotEmpty) {
      final top = widget.cards.first;
      if (top.id == pending.emailId) {
        if (pending.direction == TriageAction.star) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            widget.onClearPendingExit();
            widget.onSwipeCommit(top, TriageAction.star);
          });
        } else {
          _commitAnimatedExit(top, pending.direction);
        }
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
    _returnDirection = null;
  }

  TickerFuture _animateOffset({
    required Offset begin,
    required Offset end,
    required int milliseconds,
    required Curve curve,
  }) {
    _animController.duration = Duration(milliseconds: milliseconds);
    _offsetAnim = Tween<Offset>(begin: begin, end: end).animate(
      CurvedAnimation(parent: _animController, curve: curve),
    );
    return _animController.forward(from: 0);
  }

  void _springBack() {
    if (_exitDirection != null) return;
    _isDragging = false;
    _crossedThreshold = false;
    _isAxisDown = false;
    _animateOffset(
      begin: _dragOffset,
      end: Offset.zero,
      milliseconds: 340,
      curve: const Cubic(0.22, 1.22, 0.36, 1.0),
    );
  }

  Offset _exitTarget(TriageAction direction) {
    final size = MediaQuery.sizeOf(context);
    return switch (direction) {
      TriageAction.done => Offset(size.width * 1.35, 36),
      TriageAction.later => Offset(-size.width * 1.35, 36),
      TriageAction.trash => Offset(-size.width * 1.35, 36),
      TriageAction.unsub => Offset(0, size.height * 0.95),
      TriageAction.star => Offset.zero,
      TriageAction.replied => Offset(size.width * 1.35, 36),
    };
  }

  void _startReturn() {
    final exit = widget.undoneExit;
    if (exit == null || widget.cards.isEmpty) return;
    if (widget.cards.first.id != exit.emailId) return;
    _returnDirection = exit.direction;
    _animateOffset(
      begin: _exitTarget(exit.direction),
      end: Offset.zero,
      milliseconds: 320,
      curve: Curves.easeOutCubic,
    );
  }

  void _commitAnimatedExit(ScoredEmail email, TriageAction direction) {
    if (_exitDirection != null) return;
    HapticFeedback.mediumImpact();

    setState(() {
      _isDragging = false;
      _returnDirection = null;
      _exitDirection = direction;
      _exitingEmailId = email.id;
    });

    _animateOffset(
      begin: _dragOffset,
      end: _exitTarget(direction),
      milliseconds: 240,
      curve: const Cubic(0.32, 0.0, 0.67, 0.0),
    ).whenComplete(() {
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

  void _startDrag({required bool downAxis}) {
    if (_exitDirection != null) return;
    _animController.stop();
    _returnDirection = null;
    _ignoreDrag = false;
    _isAxisDown = downAxis;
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
      _commitAnimatedExit(top, TriageAction.trash);
    } else if (downAxis && commits(_dragOffset.dy, vy, _downThreshold, 820)) {
      HapticFeedback.mediumImpact();
      widget.onSwipeCommit(top, TriageAction.star);
      _springBack();
    } else {
      _springBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const SizedBox.shrink();

    final visible = widget.cards.take(3).toList();
    final _SwipeProgress drag = (
      right: (_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0),
      left: (-_dragOffset.dx / _horizontalThreshold).clamp(0.0, 1.0),
      down: ((_dragOffset.dy - _dragOffset.dx.abs() * 0.4) / _downThreshold)
          .clamp(0.0, 1.0),
    );

    // An exit shows its full stamp immediately, also when a button starts it.
    final _SwipeProgress stamps = switch (_exitDirection) {
      TriageAction.done => (right: 1, left: 0, down: 0),
      TriageAction.trash || TriageAction.later => (right: 0, left: 1, down: 0),
      TriageAction.unsub => (right: 0, left: 0, down: 1),
      _ => drag,
    };

    // The cards behind follow the card itself, not the stamp. Thus they do not
    // jump when a button starts the exit.
    final lift = math.max(drag.right, math.max(drag.left, drag.down));

    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var index = visible.length - 1; index >= 0; index--)
          _buildCard(
            visible[index],
            isTop: index == 0,
            depth: index == 0 ? 0 : index - lift,
            stamps: index == 0 ? stamps : (right: 0, left: 0, down: 0),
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
    required _SwipeProgress stamps,
  }) {
    final rotation = switch (_exitDirection) {
      _ when !isTop => 0.0,
      null => _dragOffset.dx * 0.00075,
      TriageAction.later || TriageAction.trash => -0.26 * _animController.value,
      TriageAction.unsub => 0.04 * _animController.value,
      TriageAction.star => 0.0,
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
            onHorizontalDragStart:
                isTop ? (_) => _startDrag(downAxis: false) : null,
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
                    // A card that slides back in is opaque. If not, its text
                    // mixes with the text of the card behind it.
                    child: _FadeIn(
                      isEnabled: !isTop || _returnDirection == null,
                      child: _EmailCard(
                        email: email,
                        isTop: isTop,
                        depth: depth,
                        stamps: stamps,
                        isLaterExit: (_exitDirection ?? _returnDirection) ==
                            TriageAction.later,
                        isUnsubExit: (_exitDirection ?? _returnDirection) ==
                            TriageAction.unsub,
                        onOpenLink: widget.onOpenLink,
                        onUnsub: isTop && widget.onUnsub != null
                            ? () => widget.onUnsub!(email)
                            : null,
                        onOpenAttachment: isTop &&
                                widget.onOpenAttachment != null
                            ? (attachment) =>
                                widget.onOpenAttachment!(email, attachment)
                            : null,
                        loadingAttachmentIds:
                            isTop ? widget.loadingAttachmentIds : const {},
                        onHeaderVerticalDragStart:
                            isTop ? (_) => _startDrag(downAxis: true) : null,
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
  const _FadeIn({required this.child, this.isEnabled = true});

  final Widget child;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: isEnabled ? 0 : 1, end: 1),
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
    required this.stamps,
    required this.isLaterExit,
    required this.isUnsubExit,
    this.onOpenLink,
    this.onUnsub,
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
  final _SwipeProgress stamps;

  /// Left drag defaults to TRASH; only the Later button uses the amber stamp.
  final bool isLaterExit;

  /// Down drag defaults to STAR; only the Unsub button uses the red stamp.
  final bool isUnsubExit;
  final Future<void> Function(Uri uri)? onOpenLink;
  final VoidCallback? onUnsub;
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
                                          child: Row(
                                            children: [
                                              Flexible(
                                                child: PriorityBadge(
                                                  priority: email.priority,
                                                ),
                                              ),
                                              if (email.isStarred) ...[
                                                const SizedBox(width: 6),
                                                Icon(
                                                  Icons.star_rounded,
                                                  size: 16,
                                                  color: c.star,
                                                  semanticLabel: 'Starred',
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (isTop && onUnsub != null)
                                          _FadeIn(
                                            child: SiftorIconButton(
                                              tooltip:
                                                  'Unsubscribe / Mute sender',
                                              size: 30,
                                              radius: 6,
                                              inset: const EdgeInsets.fromLTRB(
                                                10,
                                                9,
                                                0,
                                                9,
                                              ),
                                              borderColor: c.border,
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                onUnsub!();
                                              },
                                              child: Icon(
                                                Icons.block_rounded,
                                                size: 16,
                                                color: c.unsubText,
                                              ),
                                            ),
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
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
                          label: 'TRASH',
                        ),
                        if (!isCompact)
                          const _SwipeHint(
                            icon: Icons.arrow_downward_rounded,
                            label: 'STAR',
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
            if (stamps.right > 0.01)
              Positioned(
                top: 24,
                left: 22,
                child: _SwipeStamp(
                  label: 'DONE',
                  icon: Icons.check_rounded,
                  color: c.done,
                  progress: stamps.right,
                  angle: -0.14,
                ),
              ),

            if (stamps.left > 0.01)
              Positioned(
                top: 24,
                right: 22,
                child: _SwipeStamp(
                  label: isLaterExit ? 'LATER' : 'TRASH',
                  icon: isLaterExit
                      ? Icons.schedule_rounded
                      : Icons.delete_outline_rounded,
                  color: isLaterExit ? c.later : c.unsub,
                  progress: stamps.left,
                  angle: 0.14,
                ),
              ),

            // This stamp is also at the top. The action bar covers the bottom of
            // the card when the card moves down.
            if (stamps.down > 0.01)
              Positioned(
                top: 24,
                left: 0,
                right: 0,
                child: Center(
                  child: _SwipeStamp(
                    label: isUnsubExit ? 'UNSUB' : 'STAR',
                    icon: isUnsubExit
                        ? Icons.block_rounded
                        : Icons.star_rounded,
                    color: isUnsubExit ? c.unsub : c.star,
                    progress: stamps.down,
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

    const topPadding = EdgeInsets.only(top: 14);
    if (!hasHtml) return Padding(padding: topPadding, child: plainView);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!canToggle)
          const Padding(padding: topPadding)
        else
          Align(
            alignment: Alignment.centerRight,
            child: MergeSemantics(
              child: Semantics(
                button: true,
                child: Material(
                  type: MaterialType.transparency,
                  child: InsetInkWell(
                    inset: const EdgeInsets.fromLTRB(16, 14, 0, 10),
                    borderRadius: BorderRadius.circular(6),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showPlainText = !_showPlainText);
                    },
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceAlt,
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

  /// From 0 to 1. A release at 1 commits the swipe. A fast flick commits sooner.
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
