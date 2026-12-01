import 'dart:math' as math;

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'editor_controller.dart';
import 'editor_model.dart';

/// Layer timeline with a fixed centre playhead (SCREENS.md §2.5, §4).
///
/// * drag on empty area / unselected layer — scrub time and scroll rows;
/// * drag the selected bar — `layer.move` (one gesture, snaps);
/// * drag an edge of the selected bar — `layer.trim`;
/// * pinch — zoom time; tap — select, ruler tap — seek;
/// * header eye / lock — `layer.update`.
class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.controller});
  final EditorController controller;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

enum _Mode { none, scrub, header, move, trimStart, trimEnd, zoom }

/// Pixel geometry of the timeline (public for widget tests).
class TimelineGeometry {
  TimelineGeometry(this.size, this.c, this.vScroll);

  static const headerW = 148.0;
  static const rulerH = 26.0;
  static const rowH = EvoSize.timelineRow;
  static const handleW = 14.0;
  static const indent = 12.0;

  final Size size;
  final EditorController c;
  final double vScroll;

  double get centerX => headerW + (size.width - headerW) / 2;
  double get pps => c.pxPerSecond;

  double x(int t) => centerX + (t - c.playhead) / ticksPerSecond * pps;
  int t(double x) =>
      c.playhead + ((x - centerX) / pps * ticksPerSecond).round();
  int dt(double dx) => (dx / pps * ticksPerSecond).round();

  double rowTop(int i) => rulerH + i * rowH - vScroll;

  int? rowAt(double y) {
    if (y < rulerH) return null;
    final i = ((y - rulerH + vScroll) / rowH).floor();
    return i >= 0 ? i : null;
  }

  Rect barRect(int i, LayerRow r) {
    final top = rowTop(i) + 5;
    return Rect.fromLTRB(x(r.start), top, x(r.end), top + rowH - 10);
  }

  double get contentH => (c.rows.length + 1) * rowH;
  double get maxScroll => math.max(0, contentH - (size.height - rulerH));
}

class _TimelineViewState extends State<TimelineView> {
  double _vScroll = 0;
  _Mode _mode = _Mode.none;
  LayerRow? _target;
  Offset _start = Offset.zero;
  int _t0 = 0;
  double _v0 = 0, _pps0 = 90;
  int? _snapped;

  /// Touch-down point; the scale recognizer reports its start after the slop.
  Offset? _down;

  EditorController get c => widget.controller;

  int _frame(int t) => (t / c.frameTicks).round() * c.frameTicks;

  int _snap(int value, TimelineGeometry g) {
    if (!c.snapping) return value;
    const threshold = 10.0;
    int? best;
    var bestDist = threshold;
    for (final s in c.snapTargets(exceptId: _target?.id)) {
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
    final rows = c.rows;
    final i = g.rowAt(p.dy);
    if (i == null) {
      c.seek(g.t(p.dx));
      return;
    }
    if (i == rows.length) {
      if (p.dx < TimelineGeometry.headerW) c.openPanel(EditorPanel.add);
      return;
    }
    if (i > rows.length) return c.select(null);
    final r = rows[i];
    if (p.dx < TimelineGeometry.headerW) {
      if (p.dx > TimelineGeometry.headerW - 30) {
        return c.setLocked(r.id, !r.locked);
      }
      if (p.dx > TimelineGeometry.headerW - 56) {
        return c.setVisible(r.id, !r.visible);
      }
      return c.select(r.id);
    }
    final bar = g.barRect(i, r);
    if (bar.inflate(4).contains(p)) {
      for (final kt in r.keyTimes) {
        if ((g.x(kt) - p.dx).abs() < 10 && p.dy > bar.center.dy) {
          c.select(r.id);
          c.seek(kt);
          return;
        }
      }
      c.select(r.id);
    } else {
      c.select(null);
    }
  }

  void _onScaleStart(ScaleStartDetails d, TimelineGeometry g) {
    _snapped = null;
    if (d.pointerCount >= 2) {
      _start = d.localFocalPoint;
      _mode = _Mode.zoom;
      _pps0 = c.pxPerSecond;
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
    final sel = c.selected;
    final l = L10n.of(context);
    if (i != null &&
        sel != null &&
        !sel.locked &&
        i < c.rows.length &&
        c.rows[i].id == sel.id) {
      final bar = g.barRect(i, sel);
      if (p.dy >= bar.top - 6 && p.dy <= bar.bottom + 6) {
        _target = sel;
        if ((p.dx - bar.left).abs() <= TimelineGeometry.handleW) {
          _mode = _Mode.trimStart;
          c.beginEdit(l.trimLayerLabel);
          return;
        }
        if ((p.dx - bar.right).abs() <= TimelineGeometry.handleW) {
          _mode = _Mode.trimEnd;
          c.beginEdit(l.trimLayerLabel);
          return;
        }
        if (bar.contains(p)) {
          _mode = _Mode.move;
          c.beginEdit(l.moveLayerLabel);
          return;
        }
      }
    }
    _target = null;
    _mode = _Mode.scrub;
    _t0 = c.playhead;
    c.setPlaying(false);
  }

  void _onScaleUpdate(ScaleUpdateDetails d, TimelineGeometry g) {
    if (d.pointerCount >= 2 && _mode != _Mode.zoom) {
      if (_mode == _Mode.move ||
          _mode == _Mode.trimStart ||
          _mode == _Mode.trimEnd) {
        return;
      }
      _mode = _Mode.zoom;
      _pps0 = c.pxPerSecond;
    }
    final delta = d.localFocalPoint - _start;
    final r = _target;
    switch (_mode) {
      case _Mode.zoom:
        c.setZoom(_pps0 * d.horizontalScale);
      case _Mode.header:
        setState(() => _vScroll = (_v0 - delta.dy).clamp(0, g.maxScroll));
      case _Mode.scrub:
        _vScroll = (_v0 - delta.dy).clamp(0, g.maxScroll);
        c.seek(_t0 - g.dt(delta.dx));
        setState(() {});
      case _Mode.move when r != null:
        final dur = r.end - r.start;
        var ns = _frame(r.start + g.dt(delta.dx));
        final snappedStart = _snap(ns, g);
        if (snappedStart != ns) {
          ns = snappedStart;
        } else {
          ns = _snap(ns + dur, g) - dur;
        }
        if (r.depth == 0 && ns < 0) ns = 0;
        c.editLive({
          'op': 'layer.move',
          'layerId': r.id,
          'offset': r.offset + (ns - r.start),
        });
      case _Mode.trimStart when r != null:
        final ns = _snap(_frame(r.start + g.dt(delta.dx)), g);
        var inT = r.inPoint + (ns - r.start);
        if (_isMedia(r) && inT < 0) inT = 0;
        if (inT > r.outPoint - c.frameTicks) inT = r.outPoint - c.frameTicks;
        c.editLive({'op': 'layer.trim', 'layerId': r.id, 'in': inT});
      case _Mode.trimEnd when r != null:
        final ne = _snap(_frame(r.end + g.dt(delta.dx)), g);
        var outT = r.outPoint + (ne - r.end);
        if (outT < r.inPoint + c.frameTicks) outT = r.inPoint + c.frameTicks;
        c.editLive({'op': 'layer.trim', 'layerId': r.id, 'out': outT});
      default:
        break;
    }
  }

  static bool _isMedia(LayerRow r) =>
      r.kind == 'video' || r.kind == 'audio' || r.kind == 'image';

  void _onScaleEnd() {
    if (_mode == _Mode.move ||
        _mode == _Mode.trimStart ||
        _mode == _Mode.trimEnd) {
      c.endEdit();
    }
    _mode = _Mode.none;
    _target = null;
    _snapped = null;
    _down = null;
  }

  @override
  Widget build(BuildContext context) {
    final l = L10n.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final g = TimelineGeometry(size, c, _vScroll);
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
            child: CustomPaint(
              size: size,
              painter: TimelinePainter(
                g: TimelineGeometry(size, c, _vScroll),
                rows: c.rows,
                addLabel: l.addLayerRow,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Paints ruler, layer headers, bars, keyframe diamonds and the playhead.
/// [rows] is public so tests can check what the timeline shows.
class TimelinePainter extends CustomPainter {
  TimelinePainter({
    required this.g,
    required this.rows,
    required this.addLabel,
  });

  final TimelineGeometry g;
  final List<LayerRow> rows;
  final String addLabel;

  EditorController get c => g.c;

  static Color kindColor(String kind) => switch (kind) {
    'video' => EvoColors.layerVideo,
    'image' => EvoColors.layerImage,
    'text' => EvoColors.layerText,
    'shape' => EvoColors.layerShape,
    'audio' => EvoColors.layerAudio,
    'adjustment' => EvoColors.layerAdjustment,
    'group' => EvoColors.layerGroup,
    'solid' => EvoColors.layerEffect,
    _ => EvoColors.layerGroup,
  };

  static IconData kindIcon(String kind) => switch (kind) {
    'video' => Icons.movie_outlined,
    'image' => Icons.image_outlined,
    'audio' => Icons.music_note_outlined,
    'text' => Icons.title,
    'shape' => Icons.category_outlined,
    'group' => Icons.folder_outlined,
    'solid' => Icons.square_outlined,
    'adjustment' => Icons.tune,
    _ => Icons.layers_outlined,
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = EvoColors.background);

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, TimelineGeometry.rulerH, size.width, size.height),
    );
    canvas.drawRect(
      Rect.fromLTRB(
        math.max(TimelineGeometry.headerW, g.x(0)),
        TimelineGeometry.rulerH,
        g.x(c.duration),
        size.height,
      ),
      Paint()..color = EvoColors.surface.withValues(alpha: 0.5),
    );
    for (var i = 0; i < rows.length; i++) {
      final top = g.rowTop(i);
      if (top > size.height ||
          top + TimelineGeometry.rowH < TimelineGeometry.rulerH) {
        continue;
      }
      _paintBar(canvas, i, rows[i], size);
    }
    canvas.restore();

    _paintRuler(canvas, size);
    _paintHeaders(canvas, size);

    final px = g.centerX;
    canvas.drawLine(
      Offset(px, 6),
      Offset(px, size.height),
      Paint()
        ..color = EvoColors.playhead
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(Offset(px, 8), 5, Paint()..color = EvoColors.playhead);
  }

  void _paintBar(Canvas canvas, int i, LayerRow r, Size size) {
    final rect = g.barRect(i, r);
    if (rect.right < TimelineGeometry.headerW || rect.left > size.width) return;
    final selected = r.id == c.selectedId;
    final dim = !r.visible;
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(8));
    final base = kindColor(r.kind).withValues(alpha: dim ? 0.35 : 1);
    if (r.kind == 'group') {
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = base,
      );
    } else {
      canvas.drawRRect(rr, Paint()..color = base);
    }

    final tp = TextPainter(
      text: TextSpan(
        text: r.name,
        style: EvoType.micro.copyWith(
          color: EvoColors.textPrimary.withValues(alpha: dim ? 0.5 : 0.92),
          fontWeight: FontWeight.w600,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(0, rect.width - 20));
    final lx = math.max(rect.left + 10, TimelineGeometry.headerW + 6);
    if (lx + tp.width < rect.right - 4) {
      tp.paint(canvas, Offset(lx, rect.top + 4));
    }

    for (final kt in r.keyTimes) {
      final kx = g.x(kt);
      if (kx < TimelineGeometry.headerW || kx > size.width) continue;
      final center = Offset(kx, rect.bottom - 9);
      final onHead = (kt - c.playhead).abs() <= c.halfFrame;
      final d = Path()
        ..moveTo(center.dx, center.dy - 6)
        ..lineTo(center.dx + 6, center.dy)
        ..lineTo(center.dx, center.dy + 6)
        ..lineTo(center.dx - 6, center.dy)
        ..close();
      canvas.drawPath(
        d,
        Paint()..color = onHead ? EvoColors.keyframeActive : EvoColors.keyframe,
      );
      canvas.drawPath(
        d,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = EvoColors.scrim,
      );
    }

    if (r.locked) {
      canvas.drawRRect(rr, Paint()..color = EvoColors.scrim);
    }
    if (selected) {
      canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = r.locked ? EvoColors.textSecondary : EvoColors.accentActive,
      );
      if (!r.locked) {
        for (final hx in [rect.left + 4, rect.right - 4]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset(hx, rect.center.dy),
                width: 5,
                height: rect.height * 0.55,
              ),
              const Radius.circular(3),
            ),
            Paint()..color = EvoColors.textPrimary,
          );
        }
      }
    }
  }

  void _paintRuler(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, TimelineGeometry.rulerH),
      Paint()..color = EvoColors.background,
    );
    const steps = [0.1, 0.25, 0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0];
    final step = steps.firstWhere((s) => s * g.pps >= 64, orElse: () => 60.0);
    final t0 = g.t(TimelineGeometry.headerW) / ticksPerSecond;
    final t1 = g.t(size.width) / ticksPerSecond;
    final tick = Paint()
      ..color = EvoColors.textSecondary
      ..strokeWidth = 1;
    for (var s = (math.max(0, t0) / step).floor() * step; s <= t1; s += step) {
      final x = g.x((s * ticksPerSecond).round());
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
          style: EvoType.micro.copyWith(fontSize: 10),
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
      Paint()..color = EvoColors.surface,
    );
    for (var i = 0; i <= rows.length; i++) {
      final top = g.rowTop(i);
      if (top > size.height ||
          top + TimelineGeometry.rowH < TimelineGeometry.rulerH) {
        continue;
      }
      final cy = top + TimelineGeometry.rowH / 2;
      if (i == rows.length) {
        _icon(
          canvas,
          Icons.add_circle_outline,
          Offset(20, cy),
          EvoColors.accent,
          22,
        );
        _text(canvas, addLabel, Offset(36, cy), EvoColors.accent, w - 40);
        continue;
      }
      final r = rows[i];
      final sel = r.id == c.selectedId;
      if (sel) {
        canvas.drawRect(
          Rect.fromLTWH(0, top, w, TimelineGeometry.rowH),
          Paint()..color = EvoColors.accentSoft,
        );
        canvas.drawRect(
          Rect.fromLTWH(0, top, 3, TimelineGeometry.rowH),
          Paint()..color = EvoColors.accentActive,
        );
      }
      final fg = r.visible ? EvoColors.textPrimary : EvoColors.textSecondary;
      final ind = r.depth * TimelineGeometry.indent;
      _icon(
        canvas,
        kindIcon(r.kind),
        Offset(16 + ind, cy),
        sel ? EvoColors.accentActive : fg,
        17,
      );
      _text(canvas, r.name, Offset(30 + ind, cy), fg, w - 30 - ind - 58);
      _icon(
        canvas,
        r.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        Offset(w - 43, cy),
        fg,
        17,
      );
      _icon(
        canvas,
        r.locked ? Icons.lock_outline : Icons.lock_open_outlined,
        Offset(w - 17, cy),
        r.locked ? EvoColors.accent : EvoColors.textSecondary,
        16,
      );
      canvas.drawLine(
        Offset(0, top + TimelineGeometry.rowH),
        Offset(w, top + TimelineGeometry.rowH),
        Paint()..color = EvoColors.borderSubtle,
      );
    }
    canvas.restore();
    canvas.drawLine(
      const Offset(w, 0),
      Offset(w, size.height),
      Paint()..color = EvoColors.borderSubtle,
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
    double maxW,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: EvoType.caption.copyWith(color: color, fontSize: 11.5),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: math.max(0, maxW));
    tp.paint(canvas, Offset(leftCenter.dx, leftCenter.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant TimelinePainter old) => true;
}
