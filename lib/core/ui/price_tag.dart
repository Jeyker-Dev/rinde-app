import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:flutter/material.dart';

/// Yellow price label with a clipped left corner, used for a product's last
/// price and for offers. The yellow is only a background; the text stays dark.
class PriceTag extends StatelessWidget {
  const PriceTag({super.key, required this.text, this.style});

  /// Already formatted amount, for example `$ 1,40`.
  final String text;

  /// Base style; its font is replaced with DM Mono. Defaults to `labelLarge`.
  final TextStyle? style;

  static const double _notch = 8;

  @override
  Widget build(BuildContext context) {
    final colors = context.ahorraColors;
    final base = style ?? Theme.of(context).textTheme.labelLarge;

    // Align with factor 1 keeps the tag as wide as its text inside stretching
    // parents such as ListView or a stretched Column.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: Semantics(
        label: 'Price $text',
        excludeSemantics: true,
        child: ClipPath(
          clipper: const _PriceTagClipper(_notch),
          child: DecoratedBox(
            decoration: BoxDecoration(color: colors.priceTag),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(_notch + 6, 2, 8, 2),
              child: Text(
                text,
                style: AhorraTheme.money(base)?.copyWith(
                  color: colors.onPriceTag,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PriceTagClipper extends CustomClipper<Path> {
  const _PriceTagClipper(this.notch);

  final double notch;

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(notch, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(notch, size.height)
      ..lineTo(0, size.height / 2)
      ..close();
  }

  @override
  bool shouldReclip(_PriceTagClipper oldClipper) => oldClipper.notch != notch;
}
