import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Brand lockup: mark + EVOLION + EDITOR (BRAND.md). The mark is the layered
/// "play" from the UI concept; replace when the final brand mark is approved.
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
    final back = Path()
      ..moveTo(w * 0.08, h * 0.12)
      ..lineTo(w * 0.62, h * 0.5)
      ..lineTo(w * 0.08, h * 0.88)
      ..close();
    final front = Path()
      ..moveTo(w * 0.34, h * 0.12)
      ..lineTo(w * 0.94, h * 0.5)
      ..lineTo(w * 0.34, h * 0.88)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = EvoColors.accent.withValues(alpha: 0.45),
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
