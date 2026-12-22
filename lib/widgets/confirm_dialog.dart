import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/siftor_theme.dart';

Future<bool> showSiftorConfirmDialog({
  required BuildContext context,
  required String title,
  required String description,
  required String confirmLabel,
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
        insetPadding: const EdgeInsets.symmetric(horizontal: 20),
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
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: toneColor,
                    size: 20,
                  ),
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
                  Flexible(
                    child: Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 220),
                      decoration: BoxDecoration(
                        color: c.surfaceDeep.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border, width: 1),
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          preview,
                          style: SiftorTypography.sans(
                            size: 13,
                            height: 1.5,
                            color: c.textBody,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: c.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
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
                    const SizedBox(width: 10),
                    Material(
                      color: buttonBg,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          HapticFeedback.mediumImpact();
                          Navigator.of(dialogContext).pop(true);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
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
