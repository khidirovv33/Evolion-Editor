import 'dart:math' as math;

import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'animation_panel.dart';
import 'editor_controller.dart';

/// Human name of a property path for panels and undo labels.
String propLabel(L10n l, String path) => switch (path) {
  'transform.position' => l.propPosition,
  'transform.scale' => l.propScale,
  'transform.rotation' => l.propRotation,
  'transform.opacity' => l.propOpacity,
  'transform.anchor' => l.propAnchor,
  'text.size' => l.propTextSize,
  'text.color' || 'color' || 'shape.fill.color' => l.propColor,
  _ => path.split('.').last,
};

/// Bottom sheet host over the timeline (SCREENS.md §2.6).
class EditorPanelHost extends StatelessWidget {
  const EditorPanelHost({super.key, required this.controller});
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l = L10n.of(context);
    final (String title, Widget child) = switch (c.panel) {
      EditorPanel.add => (l.panelAdd, AddPanel(controller: c)),
      EditorPanel.properties => (
        l.panelProperties,
        PropertiesPanel(controller: c),
      ),
      EditorPanel.animation => (
        l.panelAnimation,
        AnimationPanel(controller: c),
      ),
      EditorPanel.curve => (l.panelCurve, CurvePanel(controller: c)),
      EditorPanel.none => ('', const SizedBox.shrink()),
    };
    return EvoPanel(
      title: title,
      onBack: c.panel == EditorPanel.curve
          ? () => c.openPanel(EditorPanel.animation)
          : null,
      onDone: () => c.openPanel(EditorPanel.none),
      child: child,
    );
  }
}

/// "Добавить слой": text, shapes, solid.
class AddPanel extends StatelessWidget {
  const AddPanel({super.key, required this.controller});
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l = L10n.of(context);
    final tiles = [
      (Icons.title, l.addTextTile, c.addText),
      (Icons.crop_square, l.addRect, () => c.addShape('rect')),
      (Icons.circle_outlined, l.addEllipse, () => c.addShape('ellipse')),
      (Icons.star_outline, l.addStar, () => c.addShape('star')),
      (Icons.format_color_fill, l.addSolid, c.addSolid),
    ];
    return GridView.count(
      crossAxisCount: 4,
      padding: const EdgeInsets.all(EvoSpace.m),
      mainAxisSpacing: EvoSpace.s,
      crossAxisSpacing: EvoSpace.s,
      childAspectRatio: 1,
      children: [
        for (final (icon, label, onTap) in tiles)
          EvoTile(icon: icon, label: label, onTap: onTap),
      ],
    );
  }
}

/// "Свойства": position X/Y, scale, rotation, opacity with ◆ (S2 rule).
class PropertiesPanel extends StatelessWidget {
  const PropertiesPanel({super.key, required this.controller});
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final l = L10n.of(context);
    final r = c.selected;
    final e = r == null ? null : c.evaluated[r.id];
    if (r == null || e == null) return const SizedBox.shrink();
    final id = r.id;
    final enabled = !r.locked;
    final w = c.width.toDouble(), h = c.height.toDouble();

    Widget slider({
      required String label,
      required String prop,
      required double value,
      required double min,
      required double max,
      required String Function(double) format,
      required Object Function(double v) toValue,
      required Object Function() current,
      double? defaultValue,
    }) {
      return EvoPropertySlider(
        key: ValueKey('prop-$label'),
        label: label,
        value: value,
        min: math.min(min, value),
        max: math.max(max, value),
        defaultValue: defaultValue,
        format: format,
        enabled: enabled,
        keyState: c.keyStateOf(id, prop),
        onKeyPressed: () => c.toggleKey(id, prop, current()),
        onChangeStart: (_) => c.beginEdit(l.changePropertyLabel(label)),
        onChanged: (v) => c.editLive(c.writeOp(id, prop, toValue(v))),
        onChangeEnd: (_) => c.endEdit(),
      );
    }

    List<double> pos() => c.evaluated[id]?.position ?? e.position;
    List<double> scale() => c.evaluated[id]?.scale ?? e.scale;
    String px(double v) => v.toStringAsFixed(0);
    String pct(double v) => '${(v * 100).round()}%';

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: EvoSpace.l),
      children: [
        slider(
          label: l.propPositionX,
          prop: 'transform.position',
          value: e.position[0],
          min: -w / 2,
          max: w * 1.5,
          defaultValue: w / 2,
          format: px,
          toValue: (v) => [v, pos()[1]],
          current: pos,
        ),
        slider(
          label: l.propPositionY,
          prop: 'transform.position',
          value: e.position[1],
          min: -h / 2,
          max: h * 1.5,
          defaultValue: h / 2,
          format: px,
          toValue: (v) => [pos()[0], v],
          current: pos,
        ),
        slider(
          label: l.propScale,
          prop: 'transform.scale',
          value: e.scale[0],
          min: 0,
          max: 4,
          defaultValue: 1,
          format: pct,
          toValue: (v) {
            final s = scale();
            return [v, s[0] == 0 ? v : s[1] * v / s[0]];
          },
          current: scale,
        ),
        slider(
          label: l.propRotation,
          prop: 'transform.rotation',
          value: e.rotation,
          min: -360,
          max: 360,
          defaultValue: 0,
          format: (v) => '${v.round()}°',
          toValue: (v) => v,
          current: () => c.evaluated[id]?.rotation ?? e.rotation,
        ),
        slider(
          label: l.propOpacity,
          prop: 'transform.opacity',
          value: e.opacity,
          min: 0,
          max: 1,
          defaultValue: 1,
          format: pct,
          toValue: (v) => v,
          current: () => c.evaluated[id]?.opacity ?? e.opacity,
        ),
      ],
    );
  }
}
