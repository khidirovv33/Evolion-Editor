import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../editor_state.dart';
import '../model.dart';
import '../theme.dart';

/// Renders a project frame. In the prototype the "renderer" is Flutter's
/// canvas; the production preview will come from the native engine.
class ProjectPainter extends CustomPainter {
  ProjectPainter({
    required this.project,
    required this.time,
    this.selectedId,
    this.showSelection = true,
  });

  final Project project;
  final int time;
  final String? selectedId;
  final bool showSelection;

  /// Fit transform: project px → widget px.
  static ({double k, Offset origin}) fit(Project p, Size size) {
    final k = math.min(size.width / p.width, size.height / p.height);
    final origin = Offset(
      (size.width - p.width * k) / 2,
      (size.height - p.height * k) / 2,
    );
    return (k: k, origin: origin);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final f = fit(project, size);
    final frame = f.origin & Size(project.width * f.k, project.height * f.k);
    canvas.save();
    canvas.clipRect(frame);
    canvas.drawRect(frame, Paint()..color = project.background);
    canvas.translate(f.origin.dx, f.origin.dy);
    canvas.scale(f.k);
    for (final l in project.layers.reversed) {
      if (!l.visible || !l.isVisual || !l.activeAt(time)) continue;
      _paintLayer(canvas, l);
    }
    canvas.restore();

    final sel = project.byId(selectedId);
    if (showSelection && sel != null && sel.isVisual && sel.activeAt(time)) {
      _paintSelection(canvas, f.k, f.origin, sel);
    }
  }

  void _paintLayer(Canvas canvas, Layer l) {
    final x = l.valueAt(Prop.posX, time);
    final y = l.valueAt(Prop.posY, time);
    final s = l.valueAt(Prop.scale, time);
    final r = l.valueAt(Prop.rotation, time);
    final o = l.valueAt(Prop.opacity, time).clamp(0.0, 1.0);
    if (o <= 0 || s == 0) return;

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(r * math.pi / 180);
    canvas.scale(s);
    final size = layerSize(l);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: size.width,
      height: size.height,
    );
    if (o < 1) {
      canvas.saveLayer(
        rect.inflate(40),
        Paint()..color = Color.fromRGBO(0, 0, 0, o),
      );
    }
    switch (l.type) {
      case LayerType.video:
        paintFlowPlaceholder(canvas, rect, l, (time - l.start) / usPerSecond);
      case LayerType.image:
        paintBokehPlaceholder(canvas, rect, l);
      case LayerType.text:
        final tp = textPainter(l);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      case LayerType.shape:
        _paintShape(canvas, rect, l);
      case LayerType.audio:
        break;
    }
    if (o < 1) canvas.restore();
    canvas.restore();
  }

  void _paintShape(Canvas canvas, Rect r, Layer l) {
    final paint = Paint()
      ..shader = LinearGradient(
        colors: [l.color, l.color2],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(r);
    switch (l.shape) {
      case ShapeKind.rect:
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.12)),
          paint,
        );
      case ShapeKind.ellipse:
        canvas.drawOval(r, paint);
      case ShapeKind.star:
        canvas.drawPath(starPath(r, 5), paint);
    }
  }

  void _paintSelection(Canvas canvas, double k, Offset origin, Layer l) {
    final x = l.valueAt(Prop.posX, time);
    final y = l.valueAt(Prop.posY, time);
    final s = l.valueAt(Prop.scale, time);
    final r = l.valueAt(Prop.rotation, time);
    final size = layerSize(l);
    canvas.save();
    canvas.translate(origin.dx + x * k, origin.dy + y * k);
    canvas.rotate(r * math.pi / 180);
    final w = size.width * s.abs() * k, h = size.height * s.abs() * k;
    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    final color = l.locked ? Evo.textSecondary : Evo.brightTeal;
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
    for (final c in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
      rect.centerLeft,
      rect.centerRight,
      rect.topCenter,
      rect.bottomCenter,
    ]) {
      canvas.drawCircle(c, 5, Paint()..color = Colors.white);
      canvas.drawCircle(
        c,
        5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color,
      );
    }
    // Anchor point.
    canvas.drawCircle(Offset.zero, 4, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ProjectPainter old) => true;
}

// ------------------------------------------------------------ placeholders
//
// Stand-ins for decoded media until the native engine exists. They use the
// Evolion visual language instead of photographic stock imagery.

/// Video stand-in, "Flow": graphite depth, drifting teal/violet ribbons and
/// rising particles. [seconds] is layer-local time, so it moves on playback.
void paintFlowPlaceholder(Canvas canvas, Rect r, Layer l, double seconds) {
  canvas.save();
  canvas.clipRect(r);
  canvas.drawRect(
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [const Color(0xFF0B1114), l.color, const Color(0xFF0B1114)],
        stops: const [0, 0.55, 1],
      ).createShader(r),
  );
  // Soft glow behind the ribbons.
  final glowC = Offset(r.left + r.width * 0.5, r.top + r.height * 0.52);
  canvas.drawCircle(
    glowC,
    r.width * 0.75,
    Paint()
      ..shader = RadialGradient(
        colors: [l.color2.withValues(alpha: 0.28), Colors.transparent],
      ).createShader(Rect.fromCircle(center: glowC, radius: r.width * 0.75)),
  );

  const violet = Color(0xFF7466D1);
  final ribbons = <(double, double, double, double, Color)>[
    // (centre y, amplitude, thickness, speed, colour)
    (0.40, 0.050, 0.030, 0.35, violet.withValues(alpha: 0.35)),
    (0.47, 0.070, 0.060, 0.55, l.color2.withValues(alpha: 0.30)),
    (0.53, 0.060, 0.022, 0.80, l.color2.withValues(alpha: 0.75)),
    (0.58, 0.080, 0.050, 0.45, const Color(0xFF55C7B5).withValues(alpha: 0.35)),
    (0.66, 0.040, 0.018, 0.65, violet.withValues(alpha: 0.45)),
  ];
  const steps = 48;
  for (var i = 0; i < ribbons.length; i++) {
    final (cy, amp, thick, speed, color) = ribbons[i];
    final top = Path(), bottom = <Offset>[];
    for (var s = 0; s <= steps; s++) {
      final u = s / steps;
      final x = r.left + r.width * u;
      final phase =
          u * math.pi * 2 * (1.2 + i * 0.15) +
          seconds * speed * math.pi * 2 +
          i;
      final y = r.top + r.height * (cy + amp * math.sin(phase));
      final th = r.height * thick * (0.6 + 0.4 * math.sin(phase * 0.5 + 1));
      s == 0 ? top.moveTo(x, y - th / 2) : top.lineTo(x, y - th / 2);
      bottom.add(Offset(x, y + th / 2));
    }
    for (final p in bottom.reversed) {
      top.lineTo(p.dx, p.dy);
    }
    top.close();
    canvas.drawPath(top, Paint()..color = color);
  }

  // Rising particles (deterministic per layer).
  final rnd = math.Random(l.id.hashCode);
  final dot = Paint();
  for (var i = 0; i < 46; i++) {
    final px = rnd.nextDouble();
    final speed = 0.02 + rnd.nextDouble() * 0.05;
    final py = (rnd.nextDouble() - seconds * speed) % 1.0;
    final size = r.width * (0.002 + rnd.nextDouble() * 0.005);
    dot.color = (i % 4 == 0 ? violet : l.color2).withValues(
      alpha: 0.25 + rnd.nextDouble() * 0.5,
    );
    canvas.drawCircle(
      Offset(r.left + px * r.width, r.top + py * r.height),
      size,
      dot,
    );
  }

  // Vignette.
  canvas.drawRect(
    r,
    Paint()
      ..shader = RadialGradient(
        radius: 0.9,
        colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
        stops: const [0.6, 1],
      ).createShader(r),
  );
  canvas.restore();
}

/// Photo stand-in, "Bokeh": diagonal gradient with soft light discs.
void paintBokehPlaceholder(Canvas canvas, Rect r, Layer l) {
  canvas.save();
  canvas.clipRect(r);
  canvas.drawRect(
    r,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          l.color,
          const Color(0xFF101619),
          l.color2.withValues(alpha: 0.8),
        ],
      ).createShader(r),
  );
  final rnd = math.Random(l.id.hashCode ^ 0x5eed);
  for (var i = 0; i < 14; i++) {
    final c = Offset(
      r.left + rnd.nextDouble() * r.width,
      r.top + rnd.nextDouble() * r.height,
    );
    final rad = r.width * (0.04 + rnd.nextDouble() * 0.14);
    canvas.drawCircle(
      c,
      rad,
      Paint()
        ..color = (i.isEven ? l.color2 : Colors.white).withValues(
          alpha: 0.08 + rnd.nextDouble() * 0.16,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, rad * 0.25),
    );
  }
  canvas.restore();
}

TextPainter textPainter(Layer l) => TextPainter(
  text: TextSpan(
    text: l.text.isEmpty ? ' ' : l.text,
    style: TextStyle(
      color: l.color,
      fontSize: l.fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: l.fontSize * 0.04,
      height: 1.1,
    ),
  ),
  textAlign: TextAlign.center,
  textDirection: TextDirection.ltr,
)..layout();

Size layerSize(Layer l) {
  if (l.type == LayerType.text) {
    final tp = textPainter(l);
    return Size(tp.width + 20, tp.height + 10);
  }
  return Size(l.width, l.height);
}

Path starPath(Rect r, int points) {
  final path = Path();
  final c = r.center;
  final outer = r.shortestSide / 2, inner = outer * 0.45;
  for (var i = 0; i < points * 2; i++) {
    final a = -math.pi / 2 + i * math.pi / points;
    final rad = i.isEven ? outer : inner;
    final p = c + Offset(math.cos(a) * rad, math.sin(a) * rad);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

/// Interactive preview: tap to select, drag to move, two fingers to
/// scale/rotate the selected layer (PRD PRV-5).
class CanvasView extends StatefulWidget {
  const CanvasView({super.key, required this.state});
  final EditorState state;

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

class _CanvasViewState extends State<CanvasView> {
  Offset? _focal0;
  double _x0 = 0, _y0 = 0, _s0 = 1, _r0 = 0;
  double _scaleBase = 1, _rotBase = 0;
  int _pointers = 0;
  Layer? _drag;

  /// Where the finger actually touched down. The scale recognizer reports its
  /// start only after the touch slop, so hit-testing must use this instead.
  Offset? _down;

  void _rebase(Layer l, Offset focal, int pointers, double scale, double rot) {
    final t = st.playhead;
    _focal0 = focal;
    _pointers = pointers;
    _scaleBase = scale;
    _rotBase = rot;
    _x0 = l.valueAt(Prop.posX, t);
    _y0 = l.valueAt(Prop.posY, t);
    _s0 = l.valueAt(Prop.scale, t);
    _r0 = l.valueAt(Prop.rotation, t);
  }

  EditorState get st => widget.state;

  Layer? _hit(Offset p, Size size) {
    final f = ProjectPainter.fit(st.project, size);
    final pp = (p - f.origin) / f.k;
    for (final l in st.project.layers) {
      if (!l.visible || !l.isVisual || !l.activeAt(st.playhead)) continue;
      final t = st.playhead;
      final s = l.valueAt(Prop.scale, t);
      if (s == 0) continue;
      final r = -l.valueAt(Prop.rotation, t) * math.pi / 180;
      final d = pp - Offset(l.valueAt(Prop.posX, t), l.valueAt(Prop.posY, t));
      final local =
          Offset(
            d.dx * math.cos(r) - d.dy * math.sin(r),
            d.dx * math.sin(r) + d.dy * math.cos(r),
          ) /
          s;
      final sz = layerSize(l);
      if (local.dx.abs() <= sz.width / 2 && local.dy.abs() <= sz.height / 2) {
        return l;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        return Listener(
          onPointerDown: (e) {
            if (_drag == null) _down = e.localPosition;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => st.select(_hit(d.localPosition, size)?.id),
            onScaleStart: (d) {
              var target = st.selected;
              final at = d.pointerCount == 1
                  ? (_down ?? d.localFocalPoint)
                  : d.localFocalPoint;
              final hit = _hit(at, size);
              if (target == null ||
                  !target.activeAt(st.playhead) ||
                  (hit != null && hit.id != target.id && d.pointerCount == 1)) {
                target = hit;
                st.select(hit?.id);
              }
              if (target == null || target.locked || !target.isVisual) {
                _drag = null;
                return;
              }
              if (st.playing) st.togglePlay();
              _drag = target;
              st.beginEdit('трансформация');
              // Start from the touch-down point so the slop distance is not lost.
              _rebase(target, at, d.pointerCount, 1, 0);
            },
            onScaleUpdate: (d) {
              final l = _drag;
              if (l == null || _focal0 == null) return;
              if (d.pointerCount != _pointers) {
                // A finger was added or lifted: continue from the current state
                // instead of jumping to the new focal point.
                _rebase(
                  l,
                  d.localFocalPoint,
                  d.pointerCount,
                  d.scale,
                  d.rotation,
                );
                return;
              }
              final k = ProjectPainter.fit(st.project, size).k;
              final delta = (d.localFocalPoint - _focal0!) / k;
              st.setPropLive(l, Prop.posX, _x0 + delta.dx);
              st.setPropLive(l, Prop.posY, _y0 + delta.dy);
              if (d.pointerCount >= 2 && _scaleBase != 0) {
                st.setPropLive(
                  l,
                  Prop.scale,
                  (_s0 * d.scale / _scaleBase).clamp(0.02, 8.0),
                );
                st.setPropLive(
                  l,
                  Prop.rotation,
                  _r0 + (d.rotation - _rotBase) * 180 / math.pi,
                );
              }
            },
            onScaleEnd: (_) {
              _drag = null;
              _down = null;
            },
            child: CustomPaint(
              size: size,
              painter: ProjectPainter(
                project: st.project,
                time: st.playhead,
                selectedId: st.selectedId,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Static thumbnail of a project frame (home screen).
class ProjectThumb extends StatelessWidget {
  const ProjectThumb({super.key, required this.project, this.time});
  final Project project;
  final int? time;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ColoredBox(
        color: Colors.black,
        child: CustomPaint(
          painter: ProjectPainter(
            project: project,
            time: time ?? (project.duration * 0.35).round(),
            showSelection: false,
          ),
        ),
      ),
    );
  }
}
