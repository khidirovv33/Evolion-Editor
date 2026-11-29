import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Brand lockup: mark + EVOLION + EDITOR (BRAND.md). The mark is the diamond
/// from the brand guidelines (approved 2026-11-29): an outer translucent
/// diamond with a solid bright-teal core — a nod to the keyframe ◆.
class EvoLogo extends StatelessWidget {
  const EvoLogo({super.key, this.size = 44, this.showWordmark = true});
  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final mark = CustomPaint(size: Size.square(size), painter: _MarkPainter());
    if (!showWordmark) return Semantics(label: 'Evolion Editor', child: mark);
    return Semantics(
      label: 'Evolion Editor',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          SizedBox(width: size * 0.27),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'EVOLION',
                style: TextStyle(
                  fontSize: size * 0.55,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                  height: 1,
                  color: EvoColors.textPrimary,
                ),
              ),
              SizedBox(height: size * 0.09),
              Text(
                'E D I T O R',
                style: TextStyle(
                  fontSize: size * 0.24,
                  letterSpacing: 3,
                  height: 1,
                  color: EvoColors.accent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Path diamond(double inset) => Path()
      ..moveTo(w / 2, h * inset)
      ..lineTo(w * (1 - inset), h / 2)
      ..lineTo(w / 2, h * (1 - inset))
      ..lineTo(w * inset, h / 2)
      ..close();
    final back = diamond(0.07);
    final front = diamond(0.25);
    canvas.drawPath(
      back,
      Paint()..color = EvoColors.accent.withValues(alpha: 0.35),
    );
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(
          colors: [EvoColors.brightTeal, EvoColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
