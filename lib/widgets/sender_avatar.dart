import 'package:material_ui/material_ui.dart';

import '../models/email_models.dart';
import '../theme/siftor_theme.dart';

/// The square with the initials of the sender. If [isSelected] is true, it
/// shows a check mark instead.
class SenderAvatar extends StatelessWidget {
  const SenderAvatar({
    super.key,
    required this.email,
    this.size = 40,
    this.isSelected = false,
  });

  final ScoredEmail email;
  final double size;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final c = SiftorColors.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isSelected ? c.accent : email.avatarColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected
              ? c.accentHover
              : c.isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.10),
          width: 1,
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
              // The square has a fixed size, so large text must not grow past it.
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.4),
              style: SiftorTypography.mono(
                size: size * 0.3,
                weight: FontWeight.w600,
                letterSpacing: 0.3,
                color: SiftorColors.paperOffWhite,
              ),
            ),
    );
  }
}
