import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../editor_state.dart';
import '../model.dart';
import '../theme.dart';

/// Inline panel shown over the timeline area (SCREENS.md §2.6).
class EditorPanelHost extends StatelessWidget {
  const EditorPanelHost({super.key, required this.state});
  final EditorState state;

  @override
  Widget build(BuildContext context) {
    final l = state.selected;
    final (title, body) = switch (state.panel) {
      EditorPanel.add => ('Добавить слой', AddPanel(state: state) as Widget),
      EditorPanel.transform when l != null => (
        'Трансформация',
        TransformPanel(state: state, layer: l),
      ),
      EditorPanel.animation when l != null => (
        'Анимация',
        AnimationPanel(state: state, layer: l),
      ),
      EditorPanel.curve when l != null => (
        'Кривая · ${state.curveProp.label}',
        CurvePanel(key: ValueKey('curve${l.id}'), state: state, layer: l),
      ),
      EditorPanel.text when l != null => (
        'Текст',
        TextPanel(key: ValueKey('text${l.id}'), state: state, layer: l),
      ),
      EditorPanel.shape when l != null => (
        'Фигура',
        ShapePanel(state: state, layer: l),
      ),
      _ => ('', const SizedBox.shrink()),
    };
    if (title.isEmpty) return const SizedBox.shrink();
    return Container(
      decoration: const BoxDecoration(
        color: Evo.panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(Evo.radius)),
        boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 16)],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                if (state.panel == EditorPanel.curve)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => state.openPanel(EditorPanel.animation),
                  )
                else
                  const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Готово',
                  icon: const Icon(Icons.check, color: Evo.brightTeal),
                  onPressed: () => state.openPanel(EditorPanel.none),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Evo.border),
          Expanded(child: body),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- add

class AddPanel extends StatelessWidget {
  const AddPanel({super.key, required this.state});
  final EditorState state;

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, VoidCallback)>[
      (Icons.title, 'Текст', state.addText),
      (
        Icons.crop_square,
        'Прямоугольник',
        () => state.addShape(ShapeKind.rect),
      ),
      (
        Icons.circle_outlined,
        'Эллипс',
        () => state.addShape(ShapeKind.ellipse),
      ),
      (Icons.star_outline, 'Звезда', () => state.addShape(ShapeKind.star)),
      (Icons.movie_outlined, 'Видео', () => state.addMedia(LayerType.video)),
      (Icons.image_outlined, 'Фото', () => state.addMedia(LayerType.image)),
      (Icons.music_note_outlined, 'Аудио', state.addAudio),
    ];
    return GridView.count(
      crossAxisCount: 4,
      padding: const EdgeInsets.all(12),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      children: [
        for (final (icon, label, onTap) in items)
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                color: Evo.panelHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Evo.border),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, color: Evo.teal),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(fontSize: 11),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------- transform

/// The ◆ button: grey = static, outlined teal = animated, filled = key here.
class KeyButton extends StatelessWidget {
  const KeyButton({super.key, required this.state, required this.onTap});
  final KeyState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = state == KeyState.notAnimated
        ? Evo.textSecondary
        : Evo.brightTeal;
    return IconButton(
      tooltip: switch (state) {
        KeyState.notAnimated => 'Анимировать свойство',
        KeyState.animated => 'Добавить keyframe',
        KeyState.onKey => 'Удалить keyframe',
      },
      onPressed: onTap,
      icon: Transform.rotate(
        angle: math.pi / 4,
        child: Container(
          width: 13,
          height: 13,
          decoration: BoxDecoration(
            color: state == KeyState.onKey
                ? Evo.brightTeal
                : Colors.transparent,
            border: Border.all(color: color, width: 2),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }
}

class TransformPanel extends StatelessWidget {
  const TransformPanel({super.key, required this.state, required this.layer});
  final EditorState state;
  final Layer layer;

  (double, double) _range(Prop p) => switch (p) {
    Prop.posX => (-state.project.width.toDouble(), state.project.width * 2.0),
    Prop.posY => (-state.project.height.toDouble(), state.project.height * 2.0),
    _ => (p.min, p.max),
  };

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 4),
      children: [
        if (layer.locked)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Слой заблокирован — разблокируйте его на таймлайне.',
              style: TextStyle(color: Evo.textSecondary),
            ),
          ),
        for (final p in Prop.values) _row(p),
      ],
    );
  }

  Widget _row(Prop p) {
    final ks = state.keyState(p);
    final v = layer.valueAt(p, state.playhead);
    final (lo, hi) = _range(p);
    return SizedBox(
      height: 46,
      child: Row(
        children: [
          const SizedBox(width: 16),
          SizedBox(
            width: 92,
            child: Text(
              p.label,
              style: TextStyle(
                fontSize: 13,
                color: ks == KeyState.notAnimated
                    ? Evo.textPrimary
                    : Evo.brightTeal,
              ),
            ),
          ),
          Expanded(
            child: Slider(
              value: v.clamp(lo, hi),
              min: lo,
              max: hi,
              onChangeStart: layer.locked
                  ? null
                  : (_) => state.beginEdit(p.label.toLowerCase()),
              onChanged: layer.locked
                  ? null
                  : (nv) => state.setPropLive(layer, p, nv),
            ),
          ),
          SizedBox(
            width: 58,
            child: Text(
              p.format(v),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          KeyButton(state: ks, onTap: () => state.toggleKey(p)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- animation

class AnimationPanel extends StatelessWidget {
  const AnimationPanel({super.key, required this.state, required this.layer});
  final EditorState state;
  final Layer layer;

  @override
  Widget build(BuildContext context) {
    final animated = Prop.values
        .where((p) => layer.props[p]!.animated)
        .toList();
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 12),
            IconButton(
              tooltip: 'Предыдущий keyframe',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => state.jumpKey(-1),
            ),
            Text(
              '${layer.keyTimes.length} keyframes',
              style: const TextStyle(color: Evo.textSecondary, fontSize: 12),
            ),
            IconButton(
              tooltip: 'Следующий keyframe',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => state.jumpKey(1),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => state.openPanel(EditorPanel.transform),
              icon: const Icon(Icons.open_with, size: 18),
              label: const Text('Свойства'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        Expanded(
          child: animated.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Свойства не анимированы.\nОткройте «Свойства» и нажмите ◆, чтобы начать анимацию.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Evo.textSecondary),
                    ),
                  ),
                )
              : ListView(
                  children: [for (final p in animated) _row(context, p)],
                ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Prop p) {
    final k = state.segmentKey(layer, p);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.label,
            style: const TextStyle(fontSize: 13, color: Evo.brightTeal),
          ),
          const SizedBox(height: 6),
          if (k == null)
            const Text(
              'Нужно минимум два keyframe, чтобы задать плавность.',
              style: TextStyle(color: Evo.textSecondary, fontSize: 12),
            )
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final i in Interp.values)
                  EvoChip(
                    label: i.label,
                    selected: k.interp == i,
                    onTap: () => i == Interp.custom
                        ? (state..setInterp(p, Interp.custom)).openCurve(p)
                        : state.setInterp(p, i),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- curve

class CurvePanel extends StatefulWidget {
  const CurvePanel({super.key, required this.state, required this.layer});
  final EditorState state;
  final Layer layer;

  @override
  State<CurvePanel> createState() => _CurvePanelState();
}

class _CurvePanelState extends State<CurvePanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _preview = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();
  int? _handle;

  @override
  void dispose() {
    _preview.dispose();
    super.dispose();
  }

  static const _presets = <(String, CubicBezier)>[
    ('Linear', CubicBezier.linear),
    ('In', CubicBezier.easeIn),
    ('Out', CubicBezier.easeOut),
    ('In-out', CubicBezier.easeInOut),
    ('Back', CubicBezier(0.3, -0.4, 0.6, 1.4)),
    ('Overshoot', CubicBezier(0.2, 1.6, 0.4, 1)),
  ];

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    final k = st.segmentKey(widget.layer, st.curveProp);
    if (k == null) {
      return const Center(
        child: Text(
          'Для кривой нужны два keyframe.',
          style: TextStyle(color: Evo.textSecondary),
        ),
      );
    }
    final curve = k.effectiveCurve;
    return LayoutBuilder(
      builder: (context, c) {
        final side = math
            .min(c.maxHeight - 56, c.maxWidth * 0.55)
            .clamp(80.0, 400.0);
        return Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  SizedBox(
                    width: side,
                    height: side,
                    child: GestureDetector(
                      onPanStart: (d) {
                        final cs = CurveSpace(side);
                        final p1 = cs.toPx(curve.x1, curve.y1);
                        final p2 = cs.toPx(curve.x2, curve.y2);
                        _handle =
                            (d.localPosition - p1).distance <
                                (d.localPosition - p2).distance
                            ? 1
                            : 2;
                        st.beginEdit('кривая');
                        k.curve = curve;
                        k.interp = Interp.custom;
                      },
                      onPanUpdate: (d) {
                        final (x, y) = CurveSpace(side).fromPx(d.localPosition);
                        k.curve = _handle == 1
                            ? k.curve.copyWith(x1: x, y1: y)
                            : k.curve.copyWith(x2: x, y2: y);
                        st.touch();
                      },
                      child: CustomPaint(painter: _CurvePainter(curve)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: AnimatedBuilder(
                      animation: _preview,
                      builder: (context, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _PreviewPainter(
                          curve.transform(_preview.value),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                children: [
                  for (final (name, preset) in _presets)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: EvoChip(
                        label: name,
                        selected: _same(curve, preset),
                        onTap: () => st.edit('кривая', () {
                          k.interp = Interp.custom;
                          k.curve = preset;
                        }),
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

  bool _same(CubicBezier a, CubicBezier b) =>
      (a.x1 - b.x1).abs() < 1e-3 &&
      (a.y1 - b.y1).abs() < 1e-3 &&
      (a.x2 - b.x2).abs() < 1e-3 &&
      (a.y2 - b.y2).abs() < 1e-3;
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

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.c);
  final CubicBezier c;

  @override
  void paint(Canvas canvas, Size size) {
    final cs = CurveSpace(size.width);
    Offset pt(double x, double y) => cs.toPx(x, y);
    final box = Offset.zero & size;
    final rbox = RRect.fromRectAndRadius(box, const Radius.circular(10));
    canvas.clipRRect(rbox);
    canvas.drawRRect(rbox, Paint()..color = Evo.graphite);
    // Unit square (0..1 progress) with a grid; the margin above and below
    // leaves room for overshoot curves.
    final unit = Rect.fromPoints(pt(0, 1), pt(1, 0));
    canvas.drawRect(unit, Paint()..color = Evo.panelHigh);
    final grid = Paint()..color = Evo.border;
    for (var i = 0; i <= 4; i++) {
      final gx = unit.left + unit.width * i / 4;
      final gy = unit.top + unit.height * i / 4;
      canvas.drawLine(Offset(gx, unit.top), Offset(gx, unit.bottom), grid);
      canvas.drawLine(Offset(unit.left, gy), Offset(unit.right, gy), grid);
    }
    final p0 = pt(0, 0),
        p3 = pt(1, 1),
        p1 = pt(c.x1, c.y1),
        p2 = pt(c.x2, c.y2);
    final handle = Paint()
      ..color = Evo.textSecondary
      ..strokeWidth = 1.5;
    canvas.drawLine(p0, p1, handle);
    canvas.drawLine(p3, p2, handle);
    final path = Path()
      ..moveTo(p0.dx, p0.dy)
      ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Evo.brightTeal,
    );
    for (final p in [p1, p2]) {
      canvas.drawCircle(p, 9, Paint()..color = Colors.white);
      canvas.drawCircle(p, 5, Paint()..color = Evo.teal);
    }
    for (final p in [p0, p3]) {
      canvas.drawCircle(p, 4, Paint()..color = Evo.textPrimary);
    }
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) => true;
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final x0 = 14.0, x1 = size.width - 14;
    final y = size.height / 2;
    canvas.drawLine(
      Offset(x0, y),
      Offset(x1, y),
      Paint()
        ..color = Evo.border
        ..strokeWidth = 2,
    );
    canvas.drawCircle(
      Offset(x0 + (x1 - x0) * v, y),
      11,
      Paint()..color = Evo.brightTeal,
    );
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter old) => old.v != v;
}

// ------------------------------------------------------------- text/shape

const _swatches = [
  Color(0xFFF2F5F5),
  Color(0xFF55C7B5),
  Color(0xFF24DCC5),
  Color(0xFFFFC857),
  Color(0xFFFF6B6B),
  Color(0xFF8E7CFF),
  Color(0xFF4DA3FF),
  Color(0xFF101619),
];

class _Swatches extends StatelessWidget {
  const _Swatches({required this.value, required this.onPick});
  final Color value;
  final ValueChanged<Color> onPick;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in _swatches)
          GestureDetector(
            onTap: () => onPick(c),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.toARGB32() == value.toARGB32()
                      ? Evo.brightTeal
                      : Evo.border,
                  width: c.toARGB32() == value.toARGB32() ? 3 : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class TextPanel extends StatefulWidget {
  const TextPanel({super.key, required this.state, required this.layer});
  final EditorState state;
  final Layer layer;

  @override
  State<TextPanel> createState() => _TextPanelState();
}

class _TextPanelState extends State<TextPanel> {
  late final TextEditingController _c = TextEditingController(
    text: widget.layer.text,
  );
  bool _editing = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.state, l = widget.layer;
    final unit = st.project.width / 1080;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _c,
          autofocus: l.text == 'Текст',
          decoration: InputDecoration(
            filled: true,
            fillColor: Evo.panelHigh,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            hintText: 'Введите текст',
          ),
          onChanged: (v) {
            if (!_editing) {
              st.beginEdit('текст');
              _editing = true;
            }
            l.text = v;
            st.touch();
          },
          onEditingComplete: () => _editing = false,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const SizedBox(
              width: 80,
              child: Text('Размер', style: TextStyle(fontSize: 13)),
            ),
            Expanded(
              child: Slider(
                value: (l.fontSize / unit).clamp(20, 400),
                min: 20,
                max: 400,
                onChangeStart: (_) => st.beginEdit('размер текста'),
                onChanged: (v) {
                  l.fontSize = v * unit;
                  st.touch();
                },
              ),
            ),
            SizedBox(width: 40, child: Text('${(l.fontSize / unit).round()}')),
          ],
        ),
        const SizedBox(height: 8),
        _Swatches(
          value: l.color,
          onPick: (c) => st.edit('цвет текста', () => l.color = c),
        ),
      ],
    );
  }
}

class ShapePanel extends StatelessWidget {
  const ShapePanel({super.key, required this.state, required this.layer});
  final EditorState state;
  final Layer layer;

  @override
  Widget build(BuildContext context) {
    final l = layer;
    final unit = state.project.width / 1080;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final (k, name) in const [
              (ShapeKind.rect, 'Прямоугольник'),
              (ShapeKind.ellipse, 'Эллипс'),
              (ShapeKind.star, 'Звезда'),
            ])
              EvoChip(
                label: name,
                selected: l.shape == k,
                onTap: () => state.edit('тип фигуры', () => l.shape = k),
              ),
          ],
        ),
        const SizedBox(height: 8),
        for (final (label, isW) in const [('Ширина', true), ('Высота', false)])
          Row(
            children: [
              SizedBox(
                width: 80,
                child: Text(label, style: const TextStyle(fontSize: 13)),
              ),
              Expanded(
                child: Slider(
                  value: ((isW ? l.width : l.height) / unit).clamp(20, 1600),
                  min: 20,
                  max: 1600,
                  onChangeStart: (_) => state.beginEdit('размер фигуры'),
                  onChanged: (v) {
                    if (isW) {
                      l.width = v * unit;
                    } else {
                      l.height = v * unit;
                    }
                    state.touch();
                  },
                ),
              ),
              SizedBox(
                width: 44,
                child: Text('${((isW ? l.width : l.height) / unit).round()}'),
              ),
            ],
          ),
        const SizedBox(height: 8),
        const Text(
          'Цвет',
          style: TextStyle(fontSize: 13, color: Evo.textSecondary),
        ),
        const SizedBox(height: 8),
        _Swatches(
          value: l.color,
          onPick: (c) => state.edit('цвет фигуры', () => l.color = c),
        ),
        const SizedBox(height: 14),
        const Text(
          'Второй цвет градиента',
          style: TextStyle(fontSize: 13, color: Evo.textSecondary),
        ),
        const SizedBox(height: 8),
        _Swatches(
          value: l.color2,
          onPick: (c) => state.edit('градиент фигуры', () => l.color2 = c),
        ),
      ],
    );
  }
}
