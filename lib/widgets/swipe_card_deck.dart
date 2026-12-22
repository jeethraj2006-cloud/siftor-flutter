import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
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
  });

  final List<ScoredEmail> cards;
  final PendingCardExit? pendingExit;
  final void Function(ScoredEmail email, TriageAction action) onSwipeCommit;
  final VoidCallback onClearPendingExit;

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
      _resetDragState();
      if (_bodyScrollController.hasClients) {
        _bodyScrollController.jumpTo(0);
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
    if (_exitDirection != null) return;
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
    if (_exitDirection != null || widget.cards.isEmpty) return;
    final top = widget.cards.first;
    final vx = velocity.pixelsPerSecond.dx;
    final vy = velocity.pixelsPerSecond.dy;

    if (!downAxis && (_dragOffset.dx >= _horizontalThreshold || vx > 780)) {
      _commitAnimatedExit(top, TriageAction.done);
    } else if (!downAxis && (_dragOffset.dx <= -_horizontalThreshold || vx < -780)) {
      _commitAnimatedExit(top, TriageAction.later);
    } else if (downAxis && (_dragOffset.dy >= _downThreshold || vy > 820)) {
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
                    : _exitDirection == TriageAction.unsub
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
          bodyScrollController: isTop ? _bodyScrollController : null,
          onHeaderVerticalDragStart: isTop
              ? (_) {
                  if (_exitDirection != null) return;
                  _animController.stop();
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
    this.bodyScrollController,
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
  final ScrollController? bodyScrollController;
  final GestureDragStartCallback? onHeaderVerticalDragStart;
  final GestureDragUpdateCallback? onHeaderVerticalDragUpdate;
  final GestureDragEndCallback? onHeaderVerticalDragEnd;
  final GestureDragCancelCallback? onHeaderVerticalDragCancel;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final paragraphs = email.body
        .split('\n\n')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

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
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header zone: dragging down here triggers Swipe Down: UNSUB
                // without interfering with vertical body scrolling below.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: onHeaderVerticalDragStart,
                  onVerticalDragUpdate: onHeaderVerticalDragUpdate,
                  onVerticalDragEnd: onHeaderVerticalDragEnd,
                  onVerticalDragCancel: onHeaderVerticalDragCancel,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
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
                                    crossAxisAlignment: CrossAxisAlignment.baseline,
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
                                  PriorityBadge(priority: email.priority),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          email.subject,
                          style: SiftorTypography.serif(
                            size: 26,
                            height: 1.15,
                            letterSpacing: -0.25,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 1px architectural hairline divider
                Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  color: c.border,
                ),

                // Scrollable email body strictly bounded inside Expanded
                Expanded(
                  child: SingleChildScrollView(
                    controller: bodyScrollController,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < paragraphs.length; i++) ...[
                          SelectableText(
                            paragraphs[i],
                            style: SiftorTypography.sans(
                              size: 14.5,
                              height: 1.66,
                              color: c.textBody,
                            ),
                          ),
                          if (i < paragraphs.length - 1)
                            const SizedBox(height: 12),
                        ],
                      ],
                    ),
                  ),
                ),

                // Solid swipe hint bar sitting strictly below body
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(top: BorderSide(color: c.border, width: 1)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _HintText(text: 'LEFT: LATER', color: c.textMuted),
                      _HintText(text: 'DOWN: UNSUB', color: c.textMuted),
                      _HintText(text: 'RIGHT: DONE', color: c.textMuted),
                    ],
                  ),
                ),
              ],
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
                          label: 'UNSUB',
                          icon: Icons.block_rounded,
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

class _HintText extends StatelessWidget {
  const _HintText({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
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
