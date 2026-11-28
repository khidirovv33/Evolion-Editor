import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../editor_state.dart';
import '../model.dart';
import '../theme.dart';
import 'canvas_view.dart' show paintBokehPlaceholder, paintFlowPlaceholder;

/// Layer timeline with a fixed centre playhead (SCREENS.md §2.5, §7).
///
/// Gestures:
/// * drag on empty area / unselected layer – scrub time and scroll rows;
/// * drag selected layer body – move in time (snaps to playhead/edges);
/// * drag selected layer edge – trim;
/// * pinch – zoom time;
/// * long-press then drag vertically – reorder layers;
/// * tap – select layer / keyframe, header icons toggle visibility & lock.
class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.state});
  final EditorState state;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

enum _Mode { none, scrub, header, move, trimStart, trimEnd, zoom }

class TimelineGeometry {
  TimelineGeometry(this.size, this.state, this.vScroll);

  static const headerW = 148.0;
  static const rulerH = 26.0;
  static const rowH = 44.0;
  static const handleW = 14.0;

  final Size size;
  final EditorState state;
  final double vScroll;

  double get centerX => headerW + (size.width - headerW) / 2;
  double get pps => state.pxPerSecond;

  double x(int t) => centerX + (t - state.playhead) / usPerSecond * pps;
  int t(double x) =>
      state.playhead + ((x - centerX) / pps * usPerSecond).round();
  int dt(double dx) => (dx / pps * usPerSecond).round();

  double rowTop(int i) => rulerH + i * rowH - vScroll;

  int? rowAt(double y) {
    if (y < rulerH) return null;
    final i = ((y - rulerH + vScroll) / rowH).floor();
    return i >= 0 ? i : null;
  }

  Rect barRect(int i, Layer l) {
    final top = rowTop(i) + 5;
    return Rect.fromLTRB(x(l.start), top, x(l.end), top + rowH - 10);
  }

  double get contentH => (state.project.layers.length + 1) * rowH;
  double get maxScroll =>
      math.max(0, contentH - (size.height - rulerH)).toDouble();
}

class _TimelineViewState extends State<TimelineView> {
  double _vScroll = 0;
  _Mode _mode = _Mode.none;
  Layer? _target;
  Offset _start = Offset.zero;
  int _t0 = 0, _start0 = 0, _end0 = 0;
  double _v0 = 0, _pps0 = 90;
  int? _snapped;
  int? _reorderFrom, _reorderTo;

  /// Touch-down point; the scale recognizer starts only after the slop.
  Offset? _down;

  EditorState get st => widget.state;

  int _snap(int value, TimelineGeometry g) {
    if (!st.snapping) return value;
    const threshold = 10.0;
    int? best;
    var bestDist = threshold;
    for (final s in st.snapTargets(exceptId: _target?.id)) {
      final d = (g.x(value) - g.x(s)).abs();
      if (d < bestDist) {
        bestDist = d;
        best = s;
      }
    }
    if (best != null && best != _snapped) HapticFeedback.selectionClick();
    _snapped = best;
    return best ?? value;
  }

  void _onTap(Offset p, TimelineGeometry g) {
    final layers = st.project.layers;
    final i = g.rowAt(p.dy);
    if (i == null) {
      // Ruler: jump playhead.
      st.seek(g.t(p.dx));
      return;
    }
    if (i == layers.length) {
      if (p.dx < TimelineGeometry.headerW) st.openPanel(EditorPanel.add);
      return;
    }
    if (i > layers.length) return st.select(null);
    final l = layers[i];
    if (p.dx < TimelineGeometry.headerW) {
      if (p.dx > TimelineGeometry.headerW - 30) return st.toggleLocked(l);
      if (p.dx > TimelineGeometry.headerW - 56) return st.toggleVisible(l);
      return st.select(l.id);
    }
    final bar = g.barRect(i, l);
    if (bar.inflate(4).contains(p)) {
      // Keyframe diamonds take priority on the bar's centre line.
      for (final kt in l.keyTimes) {
        final kx = g.x(l.start + kt);
        if ((kx - p.dx).abs() < 12) {
          st.select(l.id);
          st.seek(l.start + kt);
          return;
        }
      }
      st.select(l.id);
    } else {
      st.select(null);
    }
  }

  void _onScaleStart(ScaleStartDetails d, TimelineGeometry g) {
    _snapped = null;
    if (d.pointerCount >= 2) {
      _start = d.localFocalPoint;
      _mode = _Mode.zoom;
      _pps0 = st.pxPerSecond;
      return;
    }
    final p = _down ?? d.localFocalPoint;
    _start = p;
    _v0 = _vScroll;
    if (p.dx < TimelineGeometry.headerW) {
      _mode = _Mode.header;
      return;
    }
    final i = g.rowAt(p.dy);
    final sel = st.selected;
    if (i != null &&
        sel != null &&
        !sel.locked &&
        i < st.project.layers.length &&
        st.project.layers[i].id == sel.id) {
      final bar = g.barRect(i, sel);
      if (p.dy >= bar.top - 6 && p.dy <= bar.bottom + 6) {
        _target = sel;
        _start0 = sel.start;
        _end0 = sel.end;
        if ((p.dx - bar.left).abs() <= TimelineGeometry.handleW) {
          _mode = _Mode.trimStart;
          st.beginEdit('обрезка');
          return;
        }
        if ((p.dx - bar.right).abs() <= TimelineGeometry.handleW) {
          _mode = _Mode.trimEnd;
          st.beginEdit('обрезка');
          return;
        }
        if (bar.contains(p)) {
          _mode = _Mode.move;
          st.beginEdit('перемещение слоя');
          return;
        }
      }
    }
    _mode = _Mode.scrub;
    _t0 = st.playhead;
    if (st.playing) st.togglePlay();
  }

  void _onScaleUpdate(ScaleUpdateDetails d, TimelineGeometry g) {
    if (d.pointerCount >= 2 && _mode != _Mode.zoom) {
      // Second finger joined a drag: switch to zooming.
      if (_mode == _Mode.move ||
          _mode == _Mode.trimStart ||
          _mode == _Mode.trimEnd) {
        return;
      }
      _mode = _Mode.zoom;
      _pps0 = st.pxPerSecond;
    }
    final delta = d.localFocalPoint - _start;
    switch (_mode) {
      case _Mode.zoom:
        st.pxPerSecond = (_pps0 * d.horizontalScale).clamp(12.0, 900.0);
        st.touch();
      case _Mode.header:
        setState(() => _vScroll = (_v0 - delta.dy).clamp(0, g.maxScroll));
      case _Mode.scrub:
        _vScroll = (_v0 - delta.dy).clamp(0, g.maxScroll);
        st.seek(_t0 - g.dt(delta.dx));
      case _Mode.move:
        final l = _target!;
        final dur = _end0 - _start0;
        var ns = _start0 + g.dt(delta.dx);
        final snappedStart = _snap(ns, g);
        if (snappedStart != ns) {
          ns = snappedStart;
        } else {
          ns = _snap(ns + dur, g) - dur;
        }
        st.moveLive(l, ns);
      case _Mode.trimStart:
        st.trimStartLive(_target!, _snap(_start0 + g.dt(delta.dx), g));
      case _Mode.trimEnd:
        st.trimEndLive(_target!, _snap(_end0 + g.dt(delta.dx), g));
      case _Mode.none:
        break;
    }
  }

  void _onScaleEnd() {
    _mode = _Mode.none;
    _target = null;
    _snapped = null;
    _down = null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        final g = TimelineGeometry(size, st, _vScroll);
        if (_vScroll > g.maxScroll) _vScroll = g.maxScroll;
        return Listener(
          onPointerDown: (e) {
            if (_mode == _Mode.none) _down = e.localPosition;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _onTap(d.localPosition, g),
            onScaleStart: (d) => _onScaleStart(d, g),
            onScaleUpdate: (d) => _onScaleUpdate(d, g),
            onScaleEnd: (_) => _onScaleEnd(),
            onLongPressStart: (d) {
              final i = g.rowAt(d.localPosition.dy);
              if (i == null || i >= st.project.layers.length) return;
              HapticFeedback.mediumImpact();
              setState(() {
                _reorderFrom = i;
                _reorderTo = i;
              });
              st.select(st.project.layers[i].id);
            },
            onLongPressMoveUpdate: (d) {
              if (_reorderFrom == null) return;
              final i = g.rowAt(d.localPosition.dy);
              setState(
                () => _reorderTo = (i ?? 0).clamp(
                  0,
                  st.project.layers.length - 1,
                ),
              );
            },
            onLongPressEnd: (_) {
              final from = _reorderFrom, to = _reorderTo;
              setState(() {
                _reorderFrom = null;
                _reorderTo = null;
              });
              if (from != null && to != null && from != to) {
                st.reorder(st.project.layers[from], to);
              }
            },
            child: CustomPaint(
              size: size,
              painter: _TimelinePainter(g, _reorderFrom, _reorderTo),
            ),
          ),
        );
      },
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter(this.g, this.reorderFrom, this.reorderTo);

  final TimelineGeometry g;
  final int? reorderFrom, reorderTo;

  EditorState get st => g.state;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Evo.graphite);
    final layers = st.project.layers;

    // Rows and bars.
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, TimelineGeometry.rulerH, size.width, size.height),
    );
    final projEnd = g.x(st.project.duration);
    canvas.drawRect(
      Rect.fromLTRB(
        math.max(TimelineGeometry.headerW, g.x(0)),
        TimelineGeometry.rulerH,
        projEnd,
        size.height,
      ),
      Paint()..color = Evo.panel.withValues(alpha: 0.35),
    );
    for (var i = 0; i < layers.length; i++) {
      final top = g.rowTop(i);
      if (top > size.height ||
          top + TimelineGeometry.rowH < TimelineGeometry.rulerH) {
        continue;
      }
      _paintBar(canvas, i, layers[i], size);
    }
    canvas.restore();

    _paintRuler(canvas, size);
    _paintHeaders(canvas, size);

    // Reorder indicator.
    if (reorderTo != null && reorderFrom != reorderTo) {
      final y = g.rowTop(reorderTo! + (reorderTo! > reorderFrom! ? 1 : 0));
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = Evo.brightTeal
          ..strokeWidth = 2,
      );
    }

    // Playhead.
    final px = g.centerX;
    canvas.drawLine(
      Offset(px, 6),
      Offset(px, size.height),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(Offset(px, 8), 5, Paint()..color = Colors.white);
  }

  void _paintBar(Canvas canvas, int i, Layer l, Size size) {
    final r = g.barRect(i, l);
    if (r.right < TimelineGeometry.headerW || r.left > size.width) return;
    final selected = l.id == st.selectedId;
    final dim = !l.visible || reorderFrom == i;
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(8));
    final base = Evo.layerColor(l.type).withValues(alpha: dim ? 0.35 : 1);

    canvas.save();
    canvas.clipRRect(rr);
    canvas.drawRRect(rr, Paint()..color = base);
    switch (l.type) {
      case LayerType.video:
      case LayerType.image:
        // Filmstrip: each cell is a small frame of the media stand-in, sampled
        // at that cell's time. Only visible cells are drawn.
        const fw = 54.0;
        var x = r.left;
        if (x < TimelineGeometry.headerW - fw) {
          x += ((TimelineGeometry.headerW - fw - x) / fw).floor() * fw;
        }
        var n = 0;
        while (x < math.min(r.right, size.width)) {
          final fr = Rect.fromLTWH(x, r.top, fw, r.height);
          if (l.type == LayerType.video) {
            final secs = (g.t(x) - l.start) / usPerSecond;
            paintFlowPlaceholder(canvas, fr, l, secs);
          } else {
            paintBokehPlaceholder(canvas, fr, l);
          }
          canvas.drawLine(
            Offset(x, r.top),
            Offset(x, r.bottom),
            Paint()..color = Colors.black.withValues(alpha: 0.5),
          );
          x += fw;
          n++;
          if (n > 400) break;
        }
      case LayerType.audio:
        final p = Paint()..color = Evo.brightTeal.withValues(alpha: 0.75);
        final mid = r.center.dy;
        for (var x = r.left + 2; x < r.right; x += 3) {
          final local = x - g.x(l.start);
          final a =
              (math.sin(local * 0.09) * 0.5 + 0.5) *
              (math.sin(local * 0.023 + 1) * 0.35 + 0.65);
          final h = r.height * 0.42 * a;
          canvas.drawLine(
            Offset(x, mid - h),
            Offset(x, mid + h),
            p..strokeWidth = 1.6,
          );
        }
      default:
        break;
    }
    canvas.restore();

    // Name label.
    if (l.type != LayerType.audio) {
      final tp = TextPainter(
        text: TextSpan(
          text: l.type == LayerType.text ? 'T  ${l.text}' : l.name,
          style: TextStyle(
            color: Colors.white.withValues(alpha: dim ? 0.5 : 0.92),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            shadows: const [Shadow(blurRadius: 3, color: Colors.black54)],
          ),
        ),
        maxLines: 1,
        ellipsis: '…',
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: math.max(0, r.width - 20));
      final lx = math.max(r.left + 10, TimelineGeometry.headerW + 6);
      if (lx + tp.width < r.right - 4) {
        tp.paint(canvas, Offset(lx, r.top + 4));
      }
    }

    // Keyframe diamonds.
    for (final kt in l.keyTimes) {
      final kx = g.x(l.start + kt);
      if (kx < TimelineGeometry.headerW || kx > size.width) continue;
      final c = Offset(kx, r.bottom - 9);
      final onHead = (l.start + kt - st.playhead).abs() <= st.halfFrame;
      final d = Path()
        ..moveTo(c.dx, c.dy - 6)
        ..lineTo(c.dx + 6, c.dy)
        ..lineTo(c.dx, c.dy + 6)
        ..lineTo(c.dx - 6, c.dy)
        ..close();
      canvas.drawPath(
        d,
        Paint()..color = onHead ? Evo.brightTeal : Colors.white,
      );
      canvas.drawPath(
        d,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Colors.black54,
      );
    }

    if (l.locked) {
      canvas.drawRRect(
        rr,
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );
    }
    if (selected) {
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = l.locked ? Evo.textSecondary : Evo.brightTeal,
      );
      if (!l.locked) {
        for (final hx in [r.left + 4, r.right - 4]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(hx, r.center.dy),
                width: 5,
                height: r.height * 0.55,
              ),
              const Radius.circular(3),
            ),
            Paint()..color = Colors.white,
          );
        }
      }
    }
  }

  void _paintRuler(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, TimelineGeometry.rulerH),
      Paint()..color = Evo.graphite,
    );
    const steps = [0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0];
    final step = steps.firstWhere((s) => s * g.pps >= 64, orElse: () => 60.0);
    final t0 = g.t(TimelineGeometry.headerW) / usPerSecond;
    final t1 = g.t(size.width) / usPerSecond;
    final tick = Paint()
      ..color = Evo.textSecondary
      ..strokeWidth = 1;
    for (var s = (math.max(0, t0) / step).floor() * step; s <= t1; s += step) {
      final x = g.x((s * usPerSecond).round());
      if (x < TimelineGeometry.headerW) continue;
      canvas.drawLine(Offset(x, 16), Offset(x, TimelineGeometry.rulerH), tick);
      for (var k = 1; k < 4; k++) {
        final sx = x + step * g.pps * k / 4;
        canvas.drawLine(
          Offset(sx, 21),
          Offset(sx, TimelineGeometry.rulerH),
          tick,
        );
      }
      final label = step < 1
          ? s.toStringAsFixed(step < 0.5 ? 2 : 1)
          : '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).round().toString().padLeft(2, '0')}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(color: Evo.textSecondary, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + 3, 2));
    }
  }

  void _paintHeaders(Canvas canvas, Size size) {
    const w = TimelineGeometry.headerW;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, TimelineGeometry.rulerH, w, size.height));
    canvas.drawRect(
      Rect.fromLTRB(0, 0, w, size.height),
      Paint()..color = Evo.panel,
    );
    final layers = st.project.layers;
    for (var i = 0; i <= layers.length; i++) {
      final top = g.rowTop(i);
      if (top > size.height ||
          top + TimelineGeometry.rowH < TimelineGeometry.rulerH) {
        continue;
      }
      final cy = top + TimelineGeometry.rowH / 2;
      if (i == layers.length) {
        _icon(canvas, Icons.add_circle_outline, Offset(20, cy), Evo.teal, 22);
        _text(canvas, 'Слой', Offset(36, cy), Evo.teal, 12, w - 40);
        continue;
      }
      final l = layers[i];
      final sel = l.id == st.selectedId;
      if (sel) {
        canvas.drawRect(
          Rect.fromLTWH(0, top, w, TimelineGeometry.rowH),
          Paint()..color = Evo.teal.withValues(alpha: 0.12),
        );
        canvas.drawRect(
          Rect.fromLTWH(0, top, 3, TimelineGeometry.rowH),
          Paint()..color = Evo.brightTeal,
        );
      }
      final fg = l.visible ? Evo.textPrimary : Evo.textSecondary;
      _icon(
        canvas,
        Evo.layerIcon(l.type),
        Offset(16, cy),
        sel ? Evo.brightTeal : fg,
        17,
      );
      _text(canvas, l.name, Offset(30, cy), fg, 11.5, w - 30 - 54);
      _icon(
        canvas,
        l.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        Offset(w - 43, cy),
        fg,
        17,
      );
      _icon(
        canvas,
        l.locked ? Icons.lock_outline : Icons.lock_open_outlined,
        Offset(w - 17, cy),
        l.locked ? Evo.teal : Evo.textSecondary,
        16,
      );
      canvas.drawLine(
        Offset(0, top + TimelineGeometry.rowH),
        Offset(w, top + TimelineGeometry.rowH),
        Paint()..color = Evo.border.withValues(alpha: 0.6),
      );
    }
    canvas.restore();
    canvas.drawLine(
      const Offset(w, 0),
      Offset(w, size.height),
      Paint()..color = Evo.border,
    );
  }

  void _icon(
    Canvas canvas,
    IconData icon,
    Offset center,
    Color color,
    double size,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  void _text(
    Canvas canvas,
    String s,
    Offset leftCenter,
    Color color,
    double fs,
    double maxW,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: color, fontSize: fs),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(0, maxW));
    tp.paint(canvas, Offset(leftCenter.dx, leftCenter.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter old) => true;
}
