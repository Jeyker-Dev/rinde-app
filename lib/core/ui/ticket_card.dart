import 'package:ahorra_app/core/ui/ahorra_theme.dart';
import 'package:flutter/material.dart';

/// Card shaped like a paper receipt: rounded top corners and a serrated bottom
/// edge. Used for the shopping list and the SellUsdtCard.
class TicketCard extends StatelessWidget {
  const TicketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 16 + TicketEdgeClipper.toothDepth),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: TicketEdgeClipper(),
      child: Material(
        color: context.ahorraColors.surfaceCard,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Clips a rectangle with [AhorraTheme.cardRadius] top corners and a row of
/// triangular teeth along the bottom edge.
class TicketEdgeClipper extends CustomClipper<Path> {
  static const double toothWidth = 12;
  static const double toothDepth = 6;

  @override
  Path getClip(Size size) {
    const radius = AhorraTheme.cardRadius;
    final baseline = size.height - toothDepth;
    final path = Path()
      ..moveTo(0, radius)
      ..quadraticBezierTo(0, 0, radius, 0)
      ..lineTo(size.width - radius, 0)
      ..quadraticBezierTo(size.width, 0, size.width, radius)
      ..lineTo(size.width, baseline);

    // Walk right to left so each tooth points down and the gaps reach up to
    // the baseline. A last partial tooth fills any leftover width.
    var x = size.width;
    var tip = true;
    while (x > 0) {
      x = (x - toothWidth / 2).clamp(0, size.width);
      path.lineTo(x, tip ? size.height : baseline);
      tip = !tip;
    }
    return path
      ..lineTo(0, baseline)
      ..close();
  }

  @override
  bool shouldReclip(TicketEdgeClipper oldClipper) => false;
}
