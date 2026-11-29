import 'package:material_ui/material_ui.dart';

import 'model.dart';

/// Evolion design tokens (docs/design/BRAND.md).
abstract final class Evo {
  static const graphite = Color(0xFF101619);
  static const panel = Color(0xFF192226);
  static const panelHigh = Color(0xFF212C31);
  static const border = Color(0xFF2B373C);
  static const teal = Color(0xFF55C7B5);
  static const brightTeal = Color(0xFF24DCC5);
  static const textPrimary = Color(0xFFF2F5F5);
  static const textSecondary = Color(0xFF929FA3);
  static const danger = Color(0xFFE5686B);

  // Timeline layer colours.
  static const textLayer = Color(0xFF2F6F8C);
  static const shapeLayer = Color(0xFF2E8C7E);
  static const fxLayer = Color(0xFF7466D1);
  static const audioLayer = Color(0xFF1F6F66);
  static const imageLayer = Color(0xFF7A5A3A);

  static const radius = 18.0;

  static Color layerColor(LayerType t) => switch (t) {
    LayerType.video => const Color(0xFF34505E),
    LayerType.image => imageLayer,
    LayerType.text => textLayer,
    LayerType.shape => shapeLayer,
    LayerType.audio => audioLayer,
  };

  static IconData layerIcon(LayerType t) => switch (t) {
    LayerType.video => Icons.movie_outlined,
    LayerType.image => Icons.image_outlined,
    LayerType.text => Icons.title,
    LayerType.shape => Icons.category_outlined,
    LayerType.audio => Icons.music_note_outlined,
  };

  static ThemeData theme() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(
        primary: teal,
        secondary: brightTeal,
        surface: panel,
        onSurface: textPrimary,
        onPrimary: graphite,
        error: danger,
      ),
      scaffoldBackgroundColor: graphite,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: textPrimary,
        displayColor: textPrimary,
      ),
      iconTheme: const IconThemeData(color: textPrimary, size: 22),
      sliderTheme: const SliderThemeData(
        activeTrackColor: teal,
        inactiveTrackColor: border,
        thumbColor: textPrimary,
        overlayColor: Color(0x3355C7B5),
        trackHeight: 3,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: panelHigh,
        contentTextStyle: TextStyle(color: textPrimary),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: panel,
        showDragHandle: true,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: panel),
    );
  }
}

/// Small rounded "chip" used for choices across the prototype.
class EvoChip extends StatelessWidget {
  const EvoChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Evo.teal.withValues(alpha: 0.18) : Evo.panelHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? Evo.teal : Evo.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: selected ? Evo.brightTeal : Evo.textPrimary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Brand mark + wordmark lockup.
class EvoLogo extends StatelessWidget {
  const EvoLogo({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: Size.square(size), painter: _MarkPainter()),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'EVOLION',
              style: TextStyle(
                fontSize: size * 0.55,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
                height: 1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'E D I T O R',
              style: TextStyle(
                fontSize: size * 0.24,
                color: Evo.teal,
                letterSpacing: 3,
                height: 1,
              ),
            ),
          ],
        ),
      ],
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
    canvas.drawPath(back, Paint()..color = Evo.teal.withValues(alpha: 0.45));
    canvas.drawPath(
      front,
      Paint()
        ..shader = const LinearGradient(
          colors: [Evo.brightTeal, Evo.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
