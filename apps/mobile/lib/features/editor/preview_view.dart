import 'dart:math' as math;

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/log.dart';
import '../../l10n/app_localizations.dart';
import 'editor_controller.dart';
import 'editor_model.dart';

/// One visible layer of the wireframe preview, in composition pixels.
class PreviewItem {
  PreviewItem({
    required this.id,
    required this.kind,
    required this.name,
    required this.world,
    required this.box,
    required this.opacity,
    this.color,
    this.text,
    this.textSize = 0,
    this.weight = 400,
    this.geometry,
  });

  final String id, kind, name;
  final Affine world;

  /// Content box in content coordinates (centred on the content).
  final Rect box;
  final double opacity;
  final Color? color;
  final String? text;
  final double textSize;
  final int weight;
  final String? geometry;

  List<Offset> get corners => [
    world.apply(box.topLeft),
    world.apply(box.topRight),
    world.apply(box.bottomRight),
    world.apply(box.bottomLeft),
  ];

  bool contains(Offset compPoint) {
    final inv = world.inverse();
    if (inv == null) return false;
    final p = inv.apply(compPoint);
    // A little slack so thin layers can still be picked.
    return box.inflate(8).contains(p);
  }
}

Color _rgba(List<double>? c, [double alpha = 1]) {
  if (c == null || c.length < 3) return EvoColors.textPrimary;
  final a = (c.length > 3 ? c[3] : 1.0) * alpha;
  return Color.from(
    alpha: a.clamp(0.0, 1.0),
    red: c[0].clamp(0.0, 1.0),
    green: c[1].clamp(0.0, 1.0),
    blue: c[2].clamp(0.0, 1.0),
  );
}

TextStyle _textStyle(double size, int weight, Color color) => TextStyle(
  fontFamily: EvoType.family,
  package: EvoType.package,
  fontSize: math.max(1, size),
  fontWeight: FontWeight.values[((weight ~/ 100) - 1).clamp(0, 8)],
  color: color,
  height: 1.2,
);

/// Builds the draw list (top layer first) from `evaluate` at the playhead.
List<PreviewItem> buildPreviewItems(EditorController c) {
  final ev = c.evaluated;
  final out = <PreviewItem>[];
  for (final r in c.rows) {
    final e = ev[r.id];
    if (e == null || !e.active) continue;
    final l = r.layer;
    final local = e.local;
    Size size;
    String? text, geometry;
    var textSize = 0.0;
    var weight = 400;
    Color? color;
    switch (r.kind) {
      case 'group' || 'audio' || 'adjustment':
        continue;
      case 'text':
        final t = l['text'] as Map<String, dynamic>;
        text = sampleString(t['content'] as Map<String, dynamic>?, local) ?? '';
        textSize =
            sampleProp(t['size'] as Map<String, dynamic>?, local)?[0] ?? 48;
        weight = ((t['font'] as Map?)?['weight'] as int?) ?? 400;
        color = _rgba(e.color);
        final tp = TextPainter(
          text: TextSpan(
            text: text,
            style: _textStyle(textSize, weight, color),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        size = Size(math.max(tp.width, textSize * 0.5), tp.height);
      case 'shape':
        final s = l['shape'] as Map<String, dynamic>;
        final g = s['geometry'] as Map<String, dynamic>;
        geometry = g['type'] as String;
        final sz = sampleProp(g['size'] as Map<String, dynamic>?, local);
        if (sz != null && sz.length >= 2) {
          size = Size(sz[0], sz[1]);
        } else {
          final rad =
              sampleProp(
                (g['outerRadius'] ?? g['radius']) as Map<String, dynamic>?,
                local,
              )?[0] ??
              100;
          size = Size(rad * 2, rad * 2);
        }
        final fill = s['fill'] as Map<String, dynamic>?;
        color = fill != null && fill['color'] != null
            ? _rgba(sampleProp(fill['color'] as Map<String, dynamic>, local))
            : EvoColors.layerShape;
      case 'solid':
        size = Size(
          (l['width'] as num?)?.toDouble() ?? c.width.toDouble(),
          (l['height'] as num?)?.toDouble() ?? c.height.toDouble(),
        );
        color = _rgba(e.color);
      default:
        size = Size(c.width.toDouble(), c.height.toDouble());
    }
    out.add(
      PreviewItem(
        id: r.id,
        kind: r.kind,
        name: r.name,
        world: Affine.of(e.world),
        box: Rect.fromCenter(
          center: Offset.zero,
          width: size.width,
          height: size.height,
        ),
        opacity: e.opacity.clamp(0.0, 1.0),
        color: color,
        text: text,
        textSize: textSize,
        weight: weight,
        geometry: geometry,
      ),
    );
  }
  return out;
}

/// Composition preview. With an engine [PreviewSurface] (ADR-0008) the
/// engine-rendered frame is shown as a `Texture` in the composition rectangle
/// and Flutter draws only the selection on top; without one (FakeEngine,
/// desktop) it falls back to the wireframe: a box per active layer transformed
/// by its world matrix, text, selection frame.
/// Tap selects the topmost layer, drag moves it, two fingers scale/rotate.
class PreviewView extends StatefulWidget {
  const PreviewView({super.key, required this.controller});
  final EditorController controller;

  @override
  State<PreviewView> createState() => _PreviewViewState();
}

class _PreviewViewState extends State<PreviewView> {
  EditorController get c => widget.controller;

  String? _drag;
  Offset? _down, _focal0;
  int _pointers = 0;
  double _scaleBase = 1, _rotBase = 0, _rot0 = 0;
  List<double> _pos0 = const [0, 0], _scale0 = const [1, 1];
  Affine _parentInv = Affine.identity;

  // ------------------------------------------------------ engine surface

  /// Live engine preview; null until created, or for good when unsupported.
  PreviewSurface? _surface;

  /// createPreview was called (once per widget; null result = wireframe).
  bool _requested = false;
  bool _resizing = false;

  /// Buffer size wanted for the current layout (physical pixels).
  (int, int)? _wantPx;

  /// Last time passed to [PreviewSurface.show].
  int? _shown;

  @override
  void initState() {
    super.initState();
    c.addListener(_onController);
  }

  @override
  void didUpdateWidget(PreviewView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
    }
  }

  @override
  void dispose() {
    c.removeListener(_onController);
    final s = _surface;
    _surface = null;
    if (s != null) _disposeSurface(s);
    super.dispose();
  }

  static void _disposeSurface(PreviewSurface s) {
    s.dispose().catchError((Object e) {
      Log.warning('preview', 'surface dispose failed: ${e.runtimeType}');
    });
  }

  void _onController() => _show();

  /// Shows the playhead on the surface (scrub, play, seek, step).
  void _show({bool force = false}) {
    final s = _surface;
    if (s == null) return;
    final t = c.playhead;
    if (!force && t == _shown) return;
    _shown = t;
    s.show(t);
  }

  /// Preview resolution relative to the screen: the software renderer
  /// (ADR-0008) draws half the physical pixels per side; the Texture widget
  /// scales the picture up.
  static const double _previewScale = 0.5;

  /// Buffer size for a composition rectangle [k]× the composition in logical
  /// pixels: half the physical pixels, capped at the composition size, same
  /// aspect.
  (int, int) _bufferSize(double k, double dpr) {
    final s = math.min(k * dpr * _previewScale, 1.0);
    return (
      math.max(1, (c.width * s).round()),
      math.max(1, (c.height * s).round()),
    );
  }

  /// Called after layout: creates the surface once, then keeps its size in
  /// step with the layout. Requests are serialised, so bursts of layout
  /// changes coalesce into at most one resize in flight plus the latest one.
  void _sync((int, int) want) {
    _wantPx = want;
    if (!_requested) {
      _requested = true;
      _create(want);
      return;
    }
    _resizeIfNeeded();
  }

  Future<void> _create((int, int) size) async {
    PreviewSurface? s;
    try {
      s = await c.project.createPreview(size.$1, size.$2);
    } catch (e) {
      Log.warning('preview', 'createPreview failed: ${e.runtimeType}');
      return;
    }
    if (s == null) return; // no renderer here: keep the wireframe
    if (!mounted) {
      _disposeSurface(s);
      return;
    }
    setState(() => _surface = s);
    _show(force: true);
    _resizeIfNeeded();
  }

  Future<void> _resizeIfNeeded() async {
    final s = _surface;
    final want = _wantPx;
    if (s == null || want == null || _resizing) return;
    if (s.width == want.$1 && s.height == want.$2) return;
    _resizing = true;
    try {
      await s.resize(want.$1, want.$2);
    } catch (e) {
      Log.warning('preview', 'surface resize failed: ${e.runtimeType}');
      return;
    } finally {
      _resizing = false;
    }
    if (!mounted || _surface != s) return;
    _show(force: true);
    setState(() {});
    // The layout may have changed again while resizing.
    if (_wantPx != want) _resizeIfNeeded();
  }

  ({double k, Offset origin}) _fit(Size size) {
    final k = math.min(size.width / c.width, size.height / c.height);
    return (
      k: k,
      origin: Offset(
        (size.width - c.width * k) / 2,
        (size.height - c.height * k) / 2,
      ),
    );
  }

  Offset _toComp(Offset p, Size size) {
    final f = _fit(size);
    return (p - f.origin) / f.k;
  }

  String? _hit(Offset p, Size size) {
    final s = _surface;
    if (s != null) {
      // Engine hit test in buffer pixels (the buffer covers the composition
      // rectangle exactly).
      final f = _fit(size);
      final local = p - f.origin;
      return s.hitTest(
        local.dx * s.width / (c.width * f.k),
        local.dy * s.height / (c.height * f.k),
      );
    }
    final cp = _toComp(p, size);
    for (final it in buildPreviewItems(c)) {
      if (it.contains(cp)) return it.id;
    }
    return null;
  }

  void _rebase(
    String id,
    Offset focal,
    int pointers,
    double scale,
    double rot,
  ) {
    final e = c.evaluated[id];
    if (e == null) return;
    _focal0 = focal;
    _pointers = pointers;
    _scaleBase = scale;
    _rotBase = rot;
    _pos0 = e.position;
    _scale0 = e.scale;
    _rot0 = e.rotation;
    // Parent space: world = parent · local, so parent = world · local⁻¹.
    final local = localLinear(e.rotation, e.scale);
    final world = Affine.of(e.world);
    final li = local.inverse();
    final parent = li == null ? Affine.identity : world * li;
    _parentInv = parent.inverse() ?? Affine.identity;
  }

  void _onScaleStart(ScaleStartDetails d, Size size) {
    final at = d.pointerCount == 1
        ? (_down ?? d.localFocalPoint)
        : d.localFocalPoint;
    var target = c.selectedId;
    final active = target != null && (c.evaluated[target]?.active ?? false);
    final hit = _hit(at, size);
    if (!active || (hit != null && hit != target && d.pointerCount == 1)) {
      target = hit;
      c.select(hit);
    }
    final row = c.rowOf(target);
    if (target == null || row == null) return;
    if (row.locked) {
      c.onMessage(L10n.of(context).layerLocked);
      return;
    }
    c.beginEdit(L10n.of(context).transformLabel);
    if (!c.gestureActive) return;
    _drag = target;
    _rebase(target, at, d.pointerCount, 1, 0);
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Size size) {
    final id = _drag;
    if (id == null || _focal0 == null) return;
    if (d.pointerCount != _pointers) {
      _rebase(id, d.localFocalPoint, d.pointerCount, d.scale, d.rotation);
      return;
    }
    final k = _fit(size).k;
    final deltaComp = (d.localFocalPoint - _focal0!) / k;
    final delta = _parentInv.applyLinear(deltaComp);
    c.editLive(
      c.writeOp(id, 'transform.position', [
        _pos0[0] + delta.dx,
        _pos0[1] + delta.dy,
      ]),
    );
    if (d.pointerCount >= 2 && _scaleBase != 0) {
      final f = (d.scale / _scaleBase).clamp(0.02, 50.0);
      c.editLive(
        c.writeOp(id, 'transform.scale', [_scale0[0] * f, _scale0[1] * f]),
      );
      c.editLive(
        c.writeOp(
          id,
          'transform.rotation',
          _rot0 + (d.rotation - _rotBase) * 180 / math.pi,
        ),
      );
    }
  }

  void _onScaleEnd() {
    if (_drag != null) c.endEdit();
    _drag = null;
    _down = null;
    _focal0 = null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final fit = _fit(size);
        final frame = fit.origin & Size(c.width * fit.k, c.height * fit.k);
        final want = _bufferSize(fit.k, MediaQuery.devicePixelRatioOf(context));
        if (want != _wantPx && fit.k > 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _sync(want);
          });
        }
        final surface = _surface;
        final painter = CustomPaint(
          size: size,
          painter: PreviewPainter(
            items: buildPreviewItems(c),
            compSize: Size(c.width.toDouble(), c.height.toDouble()),
            background: _rgba(
              (c.comp['background'] as List?)
                  ?.map((v) => (v as num).toDouble())
                  .toList(),
            ),
            selectedId: c.selectedId,
            selectedLocked: c.selected?.locked ?? false,
            overlayOnly: surface != null,
          ),
        );
        return Listener(
          onPointerDown: (e) {
            if (_drag == null) _down = e.localPosition;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => c.select(_hit(d.localPosition, size)),
            onScaleStart: (d) => _onScaleStart(d, size),
            onScaleUpdate: (d) => _onScaleUpdate(d, size),
            onScaleEnd: (_) => _onScaleEnd(),
            child: surface == null
                ? painter
                : Stack(
                    children: [
                      Positioned.fromRect(
                        rect: frame,
                        child: Texture(
                          key: const ValueKey('preview-texture'),
                          textureId: surface.textureId,
                        ),
                      ),
                      Positioned.fill(child: painter),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

/// Paints the wireframe frame, or with [overlayOnly] (the engine texture is
/// underneath) just the outline and selection frame of the selected layer.
/// [items] is public for widget tests.
class PreviewPainter extends CustomPainter {
  PreviewPainter({
    required this.items,
    required this.compSize,
    required this.background,
    this.selectedId,
    this.selectedLocked = false,
    this.overlayOnly = false,
  });

  final List<PreviewItem> items;
  final Size compSize;
  final Color background;
  final String? selectedId;
  final bool selectedLocked;
  final bool overlayOnly;

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.min(
      size.width / compSize.width,
      size.height / compSize.height,
    );
    final origin = Offset(
      (size.width - compSize.width * k) / 2,
      (size.height - compSize.height * k) / 2,
    );
    final frame = origin & (compSize * k);
    PreviewItem? sel;
    for (final it in items) {
      if (it.id == selectedId) sel = it;
    }
    if (!overlayOnly) canvas.drawRect(frame, Paint()..color = background);
    canvas.save();
    canvas.clipRect(frame);
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(k);
    if (overlayOnly) {
      if (sel != null) _paintOutline(canvas, sel, k);
    } else {
      for (final it in items.reversed) {
        _paintItem(canvas, it, k);
      }
    }
    canvas.restore();
    canvas.drawRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = EvoColors.borderStrong,
    );

    if (sel != null) _paintSelection(canvas, sel, k, origin);
  }

  Path _shapePath(PreviewItem it) => switch (it.geometry) {
    'ellipse' => Path()..addOval(it.box),
    'star' || 'polygon' => _starPath(it.box, it.geometry == 'star'),
    _ => Path()..addRect(it.box),
  };

  /// Wireframe outline of one layer over the rendered picture (no fill).
  void _paintOutline(Canvas canvas, PreviewItem it, double k) {
    canvas.save();
    canvas.transform(it.world.toMatrix4().storage);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1 / k
      ..color = EvoColors.accentActive.withValues(alpha: 0.6);
    final path = it.kind == 'shape'
        ? _shapePath(it)
        : (Path()..addRect(it.box));
    canvas.drawPath(path, stroke);
    canvas.restore();
  }

  void _paintItem(Canvas canvas, PreviewItem it, double k) {
    canvas.save();
    canvas.transform(it.world.toMatrix4().storage);
    final r = it.box;
    final base = it.color ?? EvoColors.textSecondary;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / k
      ..color = base.withValues(alpha: 0.9 * it.opacity);
    final fill = Paint()
      ..color = base.withValues(alpha: base.a * 0.35 * it.opacity);
    switch (it.kind) {
      case 'text':
        final tp = TextPainter(
          text: TextSpan(
            text: it.text,
            style: _textStyle(
              it.textSize,
              it.weight,
              base.withValues(alpha: base.a * it.opacity),
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.drawRect(
          r,
          stroke..color = EvoColors.textSecondary.withValues(alpha: 0.4),
        );
      case 'shape':
        final path = _shapePath(it);
        canvas.drawPath(path, fill);
        canvas.drawPath(path, stroke);
      case 'solid':
        canvas.drawRect(
          r,
          Paint()..color = base.withValues(alpha: base.a * it.opacity),
        );
      default:
        canvas.drawRect(r, stroke);
        canvas.drawLine(r.topLeft, r.bottomRight, stroke);
        canvas.drawLine(r.topRight, r.bottomLeft, stroke);
    }
    canvas.restore();
  }

  Path _starPath(Rect r, bool star) {
    const points = 5;
    final n = star ? points * 2 : points;
    final path = Path();
    for (var i = 0; i < n; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / n;
      final rad = star && i.isOdd ? 0.45 : 1.0;
      final p = Offset(
        r.center.dx + math.cos(a) * r.width / 2 * rad,
        r.center.dy + math.sin(a) * r.height / 2 * rad,
      );
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  void _paintSelection(Canvas canvas, PreviewItem it, double k, Offset origin) {
    final pts = [for (final p in it.corners) origin + p * k];
    final color = selectedLocked
        ? EvoColors.textSecondary
        : EvoColors.accentActive;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = color;
    canvas.drawPath(Path()..addPolygon(pts, true), line);
    final handles = [
      ...pts,
      for (var i = 0; i < 4; i++) Offset.lerp(pts[i], pts[(i + 1) % 4], 0.5)!,
    ];
    for (final h in handles) {
      canvas.drawCircle(h, 5, Paint()..color = EvoColors.textPrimary);
      canvas.drawCircle(h, 5, line);
    }
    canvas.drawCircle(
      origin + it.world.apply(Offset.zero) * k,
      3.5,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant PreviewPainter old) => true;
}
