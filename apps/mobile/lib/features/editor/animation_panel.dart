import 'dart:math' as math;

import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'editor_controller.dart';
import 'editor_model.dart';
import 'panels.dart' show propLabel;

/// Interpolation presets shown as chips.
enum InterpKind { hold, linear, easeIn, easeOut, easeInOut, curve }

bool _sameEase(List<double> a, List<double> b) {
  for (var i = 0; i < 4; i++) {
    if ((a[i] - b[i]).abs() > 1e-3) return false;
  }
  return true;
}

InterpKind interpKindOf(Map<String, dynamic> key) {
  final interp = key['interp'] as String? ?? 'linear';
  if (interp == 'hold') return InterpKind.hold;
  if (interp != 'bezier' || key['ease'] == null) return InterpKind.linear;
  final e = numList(key['ease']);
  if (_sameEase(e, EasePresets.easeIn)) return InterpKind.easeIn;
  if (_sameEase(e, EasePresets.easeOut)) return InterpKind.easeOut;
  if (_sameEase(e, EasePresets.easeInOut)) return InterpKind.easeInOut;
  return InterpKind.curve;
}

/// Property the Animation / Curve panels work on: the chosen one if it is
/// still animated, else the first animated property of the layer.
String? currentAnimProp(EditorController c) {
  final r = c.selected;
  if (r == null) return null;
  final props = animatedProps(r.layer);
  if (props.isEmpty) return null;
  return props.contains(c.animProp) ? c.animProp : props.first;
}

/// "Анимация": animated properties, ◀ ▶ key navigation, interpolation of the
/// segment under the playhead (USER_FLOWS S2 step 6).
class AnimationPanel extends StatelessWidget {
  const AnimationPanel({super.key, required this.controller});
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l = L10n.of(context);
    final r = c.selected;
    if (r == null) return const SizedBox.shrink();
    final props = animatedProps(r.layer);
    final prop = currentAnimProp(c);
    if (prop == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(EvoSpace.l),
          child: Text(
            l.noAnimatedProps,
            style: EvoType.caption,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final key = c.segmentKey(r.id, prop);
    final kind = key == null ? null : interpKindOf(key);
    final enabled = !r.locked;

    void set(InterpKind k) {
      switch (k) {
        case InterpKind.hold:
          c.setInterp(r.id, prop, 'hold');
        case InterpKind.linear:
          c.setInterp(r.id, prop, 'linear');
        case InterpKind.easeIn:
          c.setInterp(r.id, prop, 'bezier', EasePresets.easeIn);
        case InterpKind.easeOut:
          c.setInterp(r.id, prop, 'bezier', EasePresets.easeOut);
        case InterpKind.easeInOut:
          c.setInterp(r.id, prop, 'bezier', EasePresets.easeInOut);
        case InterpKind.curve:
          if (key != null && key['interp'] != 'bezier') {
            c.setInterp(r.id, prop, 'bezier', EasePresets.curveDefault);
          }
          c.openPanel(EditorPanel.curve);
      }
    }

    final labels = {
      InterpKind.hold: l.interpHold,
      InterpKind.linear: l.interpLinear,
      InterpKind.easeIn: l.interpEaseIn,
      InterpKind.easeOut: l.interpEaseOut,
      InterpKind.easeInOut: l.interpEaseInOut,
      InterpKind.curve: l.interpCurve,
    };

    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: EvoSpace.l,
        vertical: EvoSpace.s,
      ),
      children: [
        SizedBox(
          height: EvoSize.buttonS,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final p in props)
                Padding(
                  padding: const EdgeInsets.only(right: EvoSpace.s - 2),
                  child: EvoChip(
                    label: propLabel(l, p),
                    selected: p == prop,
                    onTap: () => c.setAnimProp(p),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: EvoSpace.xs),
        Row(
          children: [
            EvoIconButton(
              icon: Icons.keyboard_arrow_left,
              tooltip: l.prevKey,
              onPressed: () => c.jumpKey(-1),
            ),
            Expanded(
              child: Text(
                l.keyCount(c.keyCount(r.id, prop)),
                style: EvoType.caption,
                textAlign: TextAlign.center,
              ),
            ),
            EvoIconButton(
              icon: Icons.keyboard_arrow_right,
              tooltip: l.nextKey,
              onPressed: () => c.jumpKey(1),
            ),
          ],
        ),
        const SizedBox(height: EvoSpace.xs),
        Wrap(
          spacing: EvoSpace.s - 2,
          runSpacing: EvoSpace.s - 2,
          children: [
            for (final k in InterpKind.values)
              EvoChip(
                label: labels[k]!,
                selected: k == kind,
                onTap: key == null || !enabled ? null : () => set(k),
              ),
          ],
        ),
      ],
    );
  }
}

/// Maps curve space (x 0..1, y with room for overshoot) to a square box.
class CurveSpace {
  CurveSpace(this.side);
  final double side;

  static const yMin = -0.45, yMax = 1.45;
  double get pad => side * 0.08;

  Offset toPx(double x, double y) =>
      Offset(pad + x * (side - 2 * pad), (yMax - y) / (yMax - yMin) * side);

  (double, double) fromPx(Offset p) => (
    ((p.dx - pad) / (side - 2 * pad)).clamp(0.0, 1.0),
    (yMax - p.dy / side * (yMax - yMin)).clamp(yMin, yMax),
  );
}

/// "Кривая": Bezier editor for the segment key; a handle drag is one gesture
/// writing `ease` (USER_FLOWS S2 step 7).
class CurvePanel extends StatefulWidget {
  const CurvePanel({super.key, required this.controller});
  final EditorController controller;

  @override
  State<CurvePanel> createState() => _CurvePanelState();
}

class _CurvePanelState extends State<CurvePanel> {
  int? _handle;
  String? _keyId;
  List<double> _ease = EasePresets.curveDefault;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final l = L10n.of(context);
    final r = c.selected;
    final prop = currentAnimProp(c);
    final key = r == null || prop == null ? null : c.segmentKey(r.id, prop);
    if (r == null ||
        prop == null ||
        key == null ||
        c.keyCount(r.id, prop) < 2) {
      return Center(child: Text(l.curveNeedsTwoKeys, style: EvoType.caption));
    }
    final curve = key['interp'] == 'bezier' && key['ease'] != null
        ? numList(key['ease'])
        : const [0.0, 0.0, 1.0, 1.0];
    final presets = <(String, List<double>)>[
      (l.interpEaseIn, EasePresets.easeIn),
      (l.interpEaseOut, EasePresets.easeOut),
      (l.interpEaseInOut, EasePresets.easeInOut),
      (l.presetBack, const [0.3, -0.4, 0.6, 1.4]),
      (l.presetOvershoot, const [0.2, 1.6, 0.4, 1.0]),
    ];
    final enabled = !r.locked;
    return LayoutBuilder(
      builder: (context, box) {
        final side = math
            .min(box.maxHeight - 56, box.maxWidth * 0.55)
            .clamp(80.0, 400.0);
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  const SizedBox(width: EvoSpace.l),
                  SizedBox(
                    width: side,
                    height: side,
                    child: GestureDetector(
                      key: const ValueKey('curve-editor'),
                      onPanStart: !enabled
                          ? null
                          : (d) {
                              final cs = CurveSpace(side);
                              final p1 = cs.toPx(curve[0], curve[1]);
                              final p2 = cs.toPx(curve[2], curve[3]);
                              _handle =
                                  (d.localPosition - p1).distance <
                                      (d.localPosition - p2).distance
                                  ? 1
                                  : 2;
                              _keyId = key['id'] as String;
                              _ease = List.of(curve);
                              c.beginEdit(l.curveLabel);
                            },
                      onPanUpdate: !enabled
                          ? null
                          : (d) {
                              final id = _keyId;
                              if (id == null) return;
                              final (x, y) = CurveSpace(side)
                                  .fromPx(d.localPosition);
                              _ease = _handle == 1
                                  ? [x, y, _ease[2], _ease[3]]
                                  : [_ease[0], _ease[1], x, y];
                              c.setEaseLive(r.id, prop, id, _ease);
                            },
                      onPanEnd: !enabled
                          ? null
                          : (_) {
                              _keyId = null;
                              c.endEdit();
                            },
                      child: CustomPaint(painter: _CurvePainter(curve)),
                    ),
                  ),
                  const SizedBox(width: EvoSpace.l),
                  Expanded(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _MotionPreviewPainter(curve),
                    ),
                  ),
                  const SizedBox(width: EvoSpace.l),
                ],
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: EvoSpace.m,
                  vertical: EvoSpace.xs,
                ),
                children: [
                  for (final (name, preset) in presets)
                    Padding(
                      padding: const EdgeInsets.only(right: EvoSpace.s - 2),
                      child: EvoChip(
                        label: name,
                        selected: _sameEase(curve, preset),
                        onTap: enabled
                            ? () => c.setInterp(r.id, prop, 'bezier', preset)
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.c);
  final List<double> c;

  @override
  void paint(Canvas canvas, Size size) {
    final cs = CurveSpace(size.width);
    Offset pt(double x, double y) => cs.toPx(x, y);
    final box = Offset.zero & size;
    final rbox = RRect.fromRectAndRadius(
      box,
      const Radius.circular(EvoRadius.s),
    );
    canvas.clipRRect(rbox);
    canvas.drawRRect(rbox, Paint()..color = EvoColors.background);
    final unit = Rect.fromPoints(pt(0, 1), pt(1, 0));
    canvas.drawRect(unit, Paint()..color = EvoColors.surfaceRaised);
    final grid = Paint()..color = EvoColors.borderSubtle;
    for (var i = 0; i <= 4; i++) {
      final gx = unit.left + unit.width * i / 4;
      final gy = unit.top + unit.height * i / 4;
      canvas.drawLine(Offset(gx, unit.top), Offset(gx, unit.bottom), grid);
      canvas.drawLine(Offset(unit.left, gy), Offset(unit.right, gy), grid);
    }
    final p0 = pt(0, 0),
        p3 = pt(1, 1),
        p1 = pt(c[0], c[1]),
        p2 = pt(c[2], c[3]);
    final handle = Paint()
      ..color = EvoColors.textSecondary
      ..strokeWidth = 1.5;
    canvas.drawLine(p0, p1, handle);
    canvas.drawLine(p3, p2, handle);
    canvas.drawPath(
      Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = EvoColors.accentActive,
    );
    for (final p in [p1, p2]) {
      canvas.drawCircle(p, 9, Paint()..color = EvoColors.textPrimary);
      canvas.drawCircle(p, 5, Paint()..color = EvoColors.accent);
    }
    for (final p in [p0, p3]) {
      canvas.drawCircle(p, 4, Paint()..color = EvoColors.textPrimary);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) => old.c != c;
}

/// Static motion preview: positions of a moving point at equal time steps.
class _MotionPreviewPainter extends CustomPainter {
  _MotionPreviewPainter(this.c);
  final List<double> c;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 24) return;
    final y = size.height / 2;
    const pad = 10.0;
    canvas.drawLine(
      Offset(pad, y),
      Offset(size.width - pad, y),
      Paint()..color = EvoColors.borderSubtle,
    );
    const n = 12;
    for (var i = 0; i <= n; i++) {
      final p = bezierEase(c, i / n);
      final x = pad + (size.width - 2 * pad) * p;
      canvas.drawCircle(
        Offset(x, y),
        i == 0 || i == n ? 6 : 4,
        Paint()
          ..color = EvoColors.accentActive.withValues(
            alpha: 0.35 + 0.65 * i / n,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MotionPreviewPainter old) => old.c != c;
}
