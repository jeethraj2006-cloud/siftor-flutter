import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/siftor_theme.dart';

Future<bool> showSiftorConfirmDialog({
  required BuildContext context,
  required String title,
  required String description,
  required String confirmLabel,
  required IconData icon,
  String? preview,
  bool isDanger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final c = SiftorColors.of(dialogContext);
      final toneColor = isDanger ? c.unsub : c.accent;
      final buttonBg = isDanger ? const Color(0xFF9E3424) : c.accent;

      return Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 390),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border, width: 1),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: toneColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: toneColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(icon, color: toneColor, size: 20),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: SiftorTypography.serif(
                    size: 24,
                    height: 1.15,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            description,
                            style: SiftorTypography.sans(
                              size: 13.5,
                              height: 1.5,
                              color: c.textMuted,
                            ),
                          ),
                          if (preview != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: c.surfaceDeep.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: c.border, width: 1),
                              ),
                              child: Text(
                                preview,
                                style: SiftorTypography.sans(
                                  size: 13,
                                  height: 1.5,
                                  color: c.textBody,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 10,
                  overflowSpacing: 8,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: c.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 11,
                        ),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.of(dialogContext).pop(false);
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
                    Material(
                      color: buttonBg,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          Navigator.of(dialogContext).pop(true);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          child: Center(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Text(
                              confirmLabel.toUpperCase(),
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
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  return result ?? false;
}
