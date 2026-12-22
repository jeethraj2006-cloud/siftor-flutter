import 'package:material_ui/material_ui.dart';

import '../theme/siftor_theme.dart';

/// An ink well with a touch area that is larger than its ink. The ink stays
/// inside [inset], so a small control can have a comfortable touch area.
class InsetInkWell extends InkResponse {
  InsetInkWell({
    super.key,
    required this.inset,
    super.onTap,
    super.borderRadius,
    Widget? child,
  }) : super(
          containedInkWell: true,
          highlightShape: BoxShape.rectangle,
          child: Padding(padding: inset, child: child),
        );

  final EdgeInsets inset;

  @override
  RectCallback getRectCallback(RenderBox referenceBox) =>
      () => inset.deflateRect(Offset.zero & referenceBox.size);
}

/// A small icon button. [inset] is the invisible touch area around the box.
class SiftorIconButton extends StatelessWidget {
  const SiftorIconButton({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
    this.size = 36,
    this.radius = 8,
    this.inset = const EdgeInsets.all(6),
    this.padding = EdgeInsets.zero,
    this.background = Colors.transparent,
    this.borderColor,
    this.selected,
  });

  /// The tooltip. A screen reader also reads this text.
  final String label;
  final VoidCallback? onTap;
  final Widget child;

  /// The height and the minimum width of the visible box.
  final double size;
  final double radius;
  final EdgeInsets inset;
  final EdgeInsets padding;
  final Color background;
  final Color? borderColor;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        onTap: onTap,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InsetInkWell(
            inset: inset,
            borderRadius: shape,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: size),
              child: Ink(
                height: size,
                padding: padding,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: shape,
                  border: borderColor == null
                      ? null
                      : Border.all(color: borderColor!, width: 1),
                ),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A text button in the mono label style.
class SiftorTextAction extends StatelessWidget {
  const SiftorTextAction({
    super.key,
    required this.label,
    required this.onTap,
    this.size = 10.5,
    this.inset = const EdgeInsets.symmetric(vertical: 14),
  });

  final String label;
  final VoidCallback onTap;
  final double size;
  final EdgeInsets inset;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InsetInkWell(
            inset: inset,
            borderRadius: BorderRadius.circular(4),
            onTap: onTap,
            child: Text(
              label,
              style: SiftorTypography.mono(
                size: size,
                weight: FontWeight.w600,
                letterSpacing: 0.8,
                color: SiftorColors.of(context).accentText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The icon and the label in the center of a button. Large text shrinks to fit.
class SiftorButtonLabel extends StatelessWidget {
  const SiftorButtonLabel({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.size = 11,
  });

  final IconData icon;
  final String label;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        children: [
          Icon(icon, size: size + 5, color: color),
          const SizedBox(width: 8),
          Text(
            label,
            style: SiftorTypography.mono(
              size: size,
              weight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
