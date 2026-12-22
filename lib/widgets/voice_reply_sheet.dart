import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../logic/local_reply_polisher.dart';
import '../models/email_models.dart';
import '../theme/siftor_theme.dart';
import 'sender_avatar.dart';
import 'touch_target.dart';

/// The text in the reply sheet. [note] is the rough note. [text] is the email
/// that Siftor sends.
typedef ReplyDraft = ({String note, String text});

class VoiceReplySheet extends StatefulWidget {
  const VoiceReplySheet({
    super.key,
    required this.email,
    required this.autoStartRecording,
    required this.onSendReply,
    this.signatureName,
    this.initialDraft,
    this.onDraftChanged,
  });

  final ScoredEmail email;
  final bool autoStartRecording;
  final void Function(ScoredEmail email, String draft) onSendReply;
  final String? signatureName;

  /// Text of an earlier reply that Siftor did not send.
  final ReplyDraft? initialDraft;

  /// Reports each change, so that the text stays when the sheet closes.
  final ValueChanged<ReplyDraft>? onDraftChanged;

  @override
  State<VoiceReplySheet> createState() => _VoiceReplySheetState();
}

class _VoiceReplySheetState extends State<VoiceReplySheet>
    with SingleTickerProviderStateMixin {
  late bool _isRecording;
  int _recordSeconds = 0;
  Timer? _timer;
  late final AnimationController _pulseController;
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _draftController = TextEditingController();
  final GlobalKey _draftKey = GlobalKey();
  bool _hasPolishedDraft = false;
  bool _justPolished = false;

  /// The recorder and the example notes are simulations. Only demo emails use
  /// them, because a canned note must not go to a real person.
  bool get _isDemo => widget.email.source == DataSourceMode.demo;

  @override
  void initState() {
    super.initState();
    _isRecording = _isDemo && widget.autoStartRecording;
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (_isRecording) {
      _startTimer();
    }
    final initialDraft = widget.initialDraft;
    if (initialDraft != null) {
      _noteController.text = initialDraft.note;
      _draftController.text = initialDraft.text;
      _hasPolishedDraft = initialDraft.text.isNotEmpty;
    }
    _noteController.addListener(() {
      if (_justPolished) {
        setState(() => _justPolished = false);
      } else {
        setState(() {});
      }
      _reportDraft();
    });
    _draftController.addListener(() {
      setState(() {});
      _reportDraft();
    });
  }

  void _reportDraft() => widget.onDraftChanged?.call(
        (note: _noteController.text, text: _draftController.text),
      );

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    _noteController.dispose();
    _draftController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _pulseController.repeat();
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _recordSeconds += 1);
      }
    });
  }

  void _stopTimer() {
    _pulseController.stop();
    _timer?.cancel();
  }

  void _toggleRecording() {
    HapticFeedback.selectionClick();
    if (_isRecording) {
      _stopTimer();
      setState(() {
        _isRecording = false;
        if (_noteController.text.trim().isEmpty) {
          _noteController.text = widget.email.suggestedVoiceNote;
        }
        _justPolished = false;
      });
    } else {
      setState(() {
        _recordSeconds = 0;
        _isRecording = true;
      });
      _startTimer();
    }
  }

  String _polish(String note) => polishNoteIntoEmail(
        note,
        widget.email.item,
        signatureName: widget.signatureName,
      );

  void _handlePolish() {
    final typed = _noteController.text.trim();
    if (typed.isEmpty && !_isDemo) return;
    final source = typed.isNotEmpty ? typed : widget.email.suggestedVoiceNote;
    if (_noteController.text.trim().isEmpty) {
      _noteController.text = source;
    }
    HapticFeedback.selectionClick();
    _stopTimer();
    final polished = _polish(source);
    _draftController.text = polished;
    setState(() {
      _isRecording = false;
      _hasPolishedDraft = true;
      _justPolished = true;
    });
    // The keyboard and a small screen can hide the draft.
    FocusScope.of(context).unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final draft = _draftKey.currentContext;
      if (draft == null) return;
      Scrollable.ensureVisible(
        draft,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _handleSend() {
    final raw = _draftController.text.trim().isNotEmpty
        ? _draftController.text.trim()
        : _polish(_noteController.text);
    if (raw.isEmpty) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(true);
    widget.onSendReply(widget.email, raw);
  }

  String _formatTimer(int secs) {
    final m = secs ~/ 60;
    final s = (secs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final canSend = _draftController.text.trim().isNotEmpty ||
        _noteController.text.trim().isNotEmpty;
    final canPolish = _isDemo || _noteController.text.trim().isNotEmpty;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          border: Border.all(color: c.border, width: 1),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Grab handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 14),
                child: Row(
                  children: [
                    SenderAvatar(email: widget.email),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reply to ${widget.email.senderName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftorTypography.serif(
                              size: 23,
                              height: 1.15,
                              color: c.textPrimary,
                            ),
                          ),
                          Text(
                            'RE: ${widget.email.subject.toUpperCase()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SiftorTypography.mono(
                              size: 10.5,
                              letterSpacing: 0.5,
                              color: c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(context).pop();
                      },
                      icon: Icon(Icons.close_rounded, color: c.textMuted),
                    ),
                  ],
                ),
              ),

              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 20),
                color: c.border,
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Simulated voice recorder
                      if (_isDemo) ...[
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: c.surfaceDeep,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.border, width: 1),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 56,
                                height: 56,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (_isRecording)
                                      AnimatedBuilder(
                                        animation: _pulseController,
                                        builder: (_, _) {
                                          final v = _pulseController.value;
                                          return Transform.scale(
                                            scale: 0.9 + v * 0.4,
                                            child: Opacity(
                                              opacity: (1 - v) * 0.45,
                                              child: Container(
                                                width: 48,
                                                height: 48,
                                                decoration: BoxDecoration(
                                                  color: c.accent,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    Material(
                                      color: _isRecording
                                          ? const Color(0xFF9E3424)
                                          : c.accent,
                                      borderRadius: BorderRadius.circular(12),
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: _toggleRecording,
                                        child: SizedBox(
                                          width: 48,
                                          height: 48,
                                          child: Icon(
                                            _isRecording
                                                ? Icons.stop_rounded
                                                : Icons.mic_none_rounded,
                                            color: SiftorColors.paperOffWhite,
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: _isRecording
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                'LISTENING · ${_formatTimer(_recordSeconds)}',
                                                style: SiftorTypography.mono(
                                                  size: 11,
                                                  weight: FontWeight.w600,
                                                  letterSpacing: 0.8,
                                                  color: c.unsubText,
                                                  tabular: true,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            'Tap stop to turn your voice note into text.',
                                            style: SiftorTypography.sans(
                                              size: 12,
                                              color: c.textMuted,
                                            ),
                                          ),
                                        ],
                                      )
                                    : Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Tap to dictate a rough note',
                                            style: SiftorTypography.sans(
                                              size: 13.5,
                                              weight: FontWeight.w600,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Simulated in Demo Mode — or type your note below.',
                                            style: SiftorTypography.sans(
                                              size: 12,
                                              color: c.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 4),
                      ],

                      // Rough note label + Use example button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(
                              top: _isDemo ? 14 : 0,
                              bottom: 6,
                            ),
                            child: Text(
                              'ROUGH NOTE',
                              style: SiftorTypography.mono(
                                size: 10.5,
                                letterSpacing: 0.8,
                                color: c.textMuted,
                              ),
                            ),
                          ),
                          if (_isDemo && _noteController.text.trim().isEmpty)
                            SiftorTextAction(
                              label: 'USE EXAMPLE',
                              inset: const EdgeInsets.fromLTRB(12, 14, 0, 6),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() {
                                  _noteController.text =
                                      widget.email.suggestedVoiceNote;
                                  _justPolished = false;
                                });
                              },
                            ),
                        ],
                      ),
                      TextField(
                        controller: _noteController,
                        minLines: 2,
                        maxLines: 4,
                        textCapitalization: TextCapitalization.sentences,
                        style:
                            SiftorTypography.sans(size: 14, color: c.textPrimary),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: c.surfaceDeep.withValues(alpha: 0.7),
                          hintText: "e.g., tell her I'm free Tuesday at 3pm",
                          hintStyle: SiftorTypography.sans(
                            size: 13.5,
                            color: c.textMuted,
                          ),
                          contentPadding: const EdgeInsets.all(12),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: c.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: c.accent),
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Polish button
                      Opacity(
                        opacity: canPolish ? 1.0 : 0.40,
                        child: SizedBox(
                          height: 42,
                          child: Material(
                            color: c.accent.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: canPolish ? _handlePolish : null,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: c.accent.withValues(alpha: 0.40),
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.auto_fix_high_rounded,
                                      size: 15,
                                      color: c.accentText,
                                    ),
                                    const SizedBox(width: 7),
                                    Text(
                                      'POLISH INTO EMAIL',
                                      style: SiftorTypography.mono(
                                        size: 11,
                                        weight: FontWeight.w600,
                                        letterSpacing: 0.85,
                                        color: c.accentText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),

                      if (_hasPolishedDraft) ...[
                        const SizedBox(height: 18),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'EDITABLE DRAFT',
                              style: SiftorTypography.mono(
                                size: 10.5,
                                letterSpacing: 0.8,
                                color: c.textMuted,
                              ),
                            ),
                            if (_justPolished)
                              Text(
                                'POLISHED LOCALLY',
                                style: SiftorTypography.mono(
                                  size: 10,
                                  weight: FontWeight.w600,
                                  letterSpacing: 0.7,
                                  color: c.doneText,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          key: _draftKey,
                          controller: _draftController,
                          minLines: 6,
                          maxLines: 12,
                          textCapitalization: TextCapitalization.sentences,
                          style: SiftorTypography.sans(
                            size: 14,
                            height: 1.5,
                            color: c.textPrimary,
                          ),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: c.surfaceDeep.withValues(alpha: 0.7),
                            contentPadding: const EdgeInsets.all(12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: c.border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(color: c.accent),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Footer
              Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border, width: 1)),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      height: 44,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: c.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          Navigator.of(context).pop();
                        },
                        child: Text(
                          'CANCEL',
                          style: SiftorTypography.mono(
                            size: 11,
                            weight: FontWeight.w600,
                            color: c.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: Opacity(
                          opacity: canSend ? 1.0 : 0.40,
                          child: Material(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: canSend ? _handleSend : null,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.send_rounded,
                                    size: 15,
                                    color: SiftorColors.paperOffWhite,
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    'SEND REPLY',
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
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
