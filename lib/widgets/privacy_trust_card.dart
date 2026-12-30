import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../config/studio_promos.dart';
import '../theme/siftor_theme.dart';
import 'touch_target.dart';

class GoogleLogoMark extends StatelessWidget {
  const GoogleLogoMark({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GoogleLogoPainter(),
    );
  }
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = w * 0.19;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      w - stroke,
      h - stroke,
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    // Red top arc
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.55, 1.85, false, paint);
    // Yellow left arc
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.35, 1.40, false, paint);
    // Green bottom arc
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.72, 1.65, false, paint);
    // Blue right arc
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.05, 0.80, false, paint);

    // Blue horizontal bar
    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(w * 0.50, h * 0.41, w * 0.48, stroke),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MutedSenderRow extends StatelessWidget {
  const _MutedSenderRow({required this.sender, required this.onUnmute});

  final String sender;
  final VoidCallback onUnmute;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            sender,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: SiftorTypography.mono(
              size: 11.5,
              letterSpacing: 0,
              color: c.textPrimary,
            ),
          ),
        ),
        TextButton(
          onPressed: () {
            HapticFeedback.selectionClick();
            onUnmute();
          },
          child: Text(
            'UNMUTE',
            style: SiftorTypography.mono(
              size: 10,
              weight: FontWeight.w600,
              letterSpacing: 0.7,
              color: c.accentText,
            ),
          ),
        ),
      ],
    );
  }
}

class PrivacyTrustDialog extends StatelessWidget {
  const PrivacyTrustDialog({
    super.key,
    required this.isFirstLaunch,
    required this.isConnected,
    required this.gmailEmail,
    required this.gmailError,
    required this.isConnectingGmail,
    required this.isLoadingGmail,
    required this.syncGmailActions,
    required this.mutedSenders,
    this.clearedToday = 0,
    this.clearedTotal = 0,
    required this.onUnmuteSender,
    required this.onToggleSyncGmailActions,
    required this.onConnectGmail,
    required this.onDisconnectGmail,
    required this.onRefreshGmail,
    required this.onDismiss,
  });

  final bool isFirstLaunch;
  final bool isConnected;
  final String? gmailEmail;
  final String? gmailError;
  final bool isConnectingGmail;
  final bool isLoadingGmail;
  final bool syncGmailActions;
  final List<String> mutedSenders;
  final int clearedToday;
  final int clearedTotal;
  final ValueChanged<String> onUnmuteSender;
  final VoidCallback onToggleSyncGmailActions;
  final VoidCallback onConnectGmail;
  final VoidCallback onDisconnectGmail;
  final VoidCallback onRefreshGmail;
  final VoidCallback onDismiss;

  static const List<(IconData, String)> _bullets = [
    (
      Icons.lock_outline_rounded,
      "We literally can't read your emails. Siftor connects directly from your phone to your inbox—no middleman servers.",
    ),
    (
      Icons.memory_rounded,
      'Smart sorting happens 100% on your device using sender rules, never by uploading your inbox to the cloud.',
    ),
    (
      Icons.visibility_off_outlined,
      'No tracking, no ads, no AI training on your emails.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    final studioApps = getVisibleStudioApps();

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border, width: 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.accent.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: c.accent.withValues(alpha: 0.30),
                          ),
                        ),
                        child: Icon(
                          Icons.verified_user_outlined,
                          color: c.accent,
                          size: 22,
                        ),
                      ),
                      SiftorIconButton(
                        tooltip: 'Close',
                        size: 24,
                        inset: const EdgeInsets.fromLTRB(24, 0, 0, 20),
                        onTap: isConnectingGmail
                            ? null
                            : () {
                                HapticFeedback.selectionClick();
                                onDismiss();
                              },
                        child: Icon(Icons.close_rounded, color: c.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  RichText(
                    text: TextSpan(
                      style: SiftorTypography.serif(
                        size: 33,
                        height: 1.1,
                        color: c.textPrimary,
                      ),
                      children: [
                        const TextSpan(text: 'Zero-Server '),
                        TextSpan(
                          text: 'Privacy',
                          style: SiftorTypography.serif(
                            size: 33,
                            height: 1.1,
                            style: FontStyle.italic,
                            color: c.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Built so your inbox stays exclusively yours—from the very first swipe.',
                    style: SiftorTypography.sans(
                      size: 13.5,
                      height: 1.5,
                      color: c.textMuted,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Divider(height: 1, thickness: 1, color: c.border),
                  const SizedBox(height: 16),

                  for (var i = 0; i < _bullets.length; i++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          margin: const EdgeInsets.only(top: 2),
                          decoration: BoxDecoration(
                            color: c.surfaceDeep,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.border),
                          ),
                          child: Icon(
                            _bullets[i].$1,
                            size: 16,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _bullets[i].$2,
                            style: SiftorTypography.sans(
                              size: 13,
                              height: 1.5,
                              color: c.textBody,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (i < _bullets.length - 1) const SizedBox(height: 13),
                  ],

                  if (isConnected) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.done.withValues(alpha: c.isDark ? 0.10 : 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.done.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'GMAIL CONNECTED · LIVE',
                                      style: SiftorTypography.mono(
                                        size: 10,
                                        weight: FontWeight.w600,
                                        letterSpacing: 0.8,
                                        color: c.doneText,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      gmailEmail ?? 'Your Gmail inbox',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: SiftorTypography.mono(
                                        size: 11.5,
                                        letterSpacing: 0,
                                        color: c.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Refresh Gmail',
                                onPressed: isLoadingGmail
                                    ? null
                                    : () {
                                        HapticFeedback.selectionClick();
                                        onRefreshGmail();
                                      },
                                icon: isLoadingGmail
                                    ? SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: c.accent,
                                        ),
                                      )
                                    : Icon(
                                        Icons.refresh_rounded,
                                        size: 18,
                                        color: c.textPrimary,
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Divider(
                            height: 1,
                            color: c.done.withValues(alpha: 0.22),
                          ),
                          const SizedBox(height: 8),
                          // One label for the text and the switch.
                          MergeSemantics(
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Sync actions to Gmail',
                                        style: SiftorTypography.sans(
                                          size: 12.5,
                                          weight: FontWeight.w600,
                                          color: c.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        syncGmailActions
                                            ? 'On: Right = Done · Left = Trash · Down = Star & Read.'
                                            : 'Safe dry-run: swipes stay local.',
                                        style: SiftorTypography.sans(
                                          size: 11.5,
                                          color: c.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch(
                                  value: syncGmailActions,
                                  activeThumbColor: SiftorColors.paperOffWhite,
                                  activeTrackColor: c.done,
                                  onChanged: (_) {
                                    HapticFeedback.selectionClick();
                                    onToggleSyncGmailActions();
                                  },
                                ),
                              ],
                            ),
                          ),
                          if (mutedSenders.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${mutedSenders.length} MUTED · LOW PRIORITY',
                              style: SiftorTypography.mono(
                                size: 10,
                                letterSpacing: 0.7,
                                color: c.textMuted,
                              ),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 132),
                              child: ListView(
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                children: [
                                  for (final sender in mutedSenders)
                                    _MutedSenderRow(
                                      sender: sender,
                                      onUnmute: () => onUnmuteSender(sender),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  if (isConnected ||
                      clearedToday > 0 ||
                      clearedTotal > 0 ||
                      mutedSenders.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceDeep,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: Text(
                        clearedTotal > clearedToday
                            ? 'TODAY: $clearedToday CLEARED · ${mutedSenders.length} SENDERS MUTED · $clearedTotal TOTAL'
                            : 'TODAY: $clearedToday CLEARED · ${mutedSenders.length} SENDERS MUTED',
                        style: SiftorTypography.mono(
                          size: 10,
                          weight: FontWeight.w500,
                          letterSpacing: 0.7,
                          color: c.textMuted,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],

                  if (gmailError != null && gmailError!.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: c.unsub.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: c.unsub.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        gmailError!,
                        style: SiftorTypography.sans(
                          size: 12,
                          height: 1.4,
                          color: c.unsubText,
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  if (!isConnected) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: isConnectingGmail
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  onConnectGmail();
                                },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: c.isDark
                                    ? const Color(0xFF4A443C)
                                    : c.border,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: isConnectingGmail
                                  ? [
                                      const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF6B6860),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          'Connecting Gmail...',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: SiftorTypography.sans(
                                            size: 14,
                                            weight: FontWeight.w600,
                                            color: const Color(0xFF181715),
                                          ),
                                        ),
                                      ),
                                    ]
                                  : [
                                      const GoogleLogoMark(size: 18),
                                      const SizedBox(width: 10),
                                      Text(
                                        'Connect Gmail',
                                        style: SiftorTypography.sans(
                                          size: 14,
                                          weight: FontWeight.w600,
                                          color: const Color(0xFF181715),
                                        ),
                                      ),
                                    ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'TOKEN KEPT IN MEMORY ONLY',
                        textAlign: TextAlign.center,
                        style: SiftorTypography.mono(
                          size: 9.5,
                          letterSpacing: 0.65,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ] else
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: Material(
                        color: c.unsub.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onDisconnectGmail();
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: c.unsub.withValues(alpha: 0.40),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            child: SiftorButtonLabel(
                              icon: Icons.logout_rounded,
                              label: 'DISCONNECT GMAIL',
                              color: c.unsubText,
                            ),
                          ),
                        ),
                      ),
                    ),

                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: TextButton(
                      onPressed: isConnectingGmail
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              onDismiss();
                            },
                      child: Text(
                        isFirstLaunch ? 'START SWIPING' : 'BACK TO INBOX',
                        style: SiftorTypography.mono(
                          size: 11,
                          weight: FontWeight.w500,
                          letterSpacing: 0.9,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ),

                  // Slot B: Compact Studio & Tools row list at the bottom of the sheet
                  if (studioApps.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Divider(height: 1, thickness: 1, color: c.border),
                    const SizedBox(height: 18),
                    Text(
                      'STUDIO & TOOLS',
                      style: SiftorTypography.mono(
                        size: 10,
                        weight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: c.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: c.surfaceDeep.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Column(
                          children: [
                            for (var i = 0; i < studioApps.length; i++) ...[
                              InkWell(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  openStudioPromoUri(studioApps[i].safeUri);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    studioApps[i].name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style:
                                                        SiftorTypography.serif(
                                                      size: 19,
                                                      height: 1.15,
                                                      color: c.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                if (studioApps[i].badge !=
                                                        null &&
                                                    studioApps[i]
                                                        .badge!
                                                        .isNotEmpty) ...[
                                                  const SizedBox(width: 8),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: c.accent
                                                          .withValues(
                                                        alpha: 0.10,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        4,
                                                      ),
                                                      border: Border.all(
                                                        color: c.accent
                                                            .withValues(
                                                          alpha: 0.35,
                                                        ),
                                                      ),
                                                    ),
                                                    child: Text(
                                                      studioApps[i]
                                                          .badge!
                                                          .toUpperCase(),
                                                      style:
                                                          SiftorTypography.mono(
                                                        size: 9,
                                                        weight: FontWeight.w600,
                                                        letterSpacing: 0.7,
                                                        color: c.accentText,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              studioApps[i].tagline,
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
                                      const SizedBox(width: 12),
                                      Icon(
                                        Icons.north_east_rounded,
                                        size: 16,
                                        color: c.textMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (i < studioApps.length - 1)
                                Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: c.border,
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
