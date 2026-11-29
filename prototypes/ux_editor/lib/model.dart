// UX prototype data model. Not the production project format:
// time is stored in integer microseconds here; the real engine will use a
// rational timebase (see PRD TL-8). Layers own their keyframes in layer-local
// time, so moving a layer in time moves its animation with it.

import 'dart:math' as math;
import 'dart:ui' show Color;

const int usPerSecond = 1000000;

enum LayerType { video, image, text, shape, audio }

enum ShapeKind { rect, ellipse, star }

/// Interpolation of the segment that LEAVES a keyframe.
enum Interp { hold, linear, easeIn, easeOut, easeInOut, custom }

enum Prop { posX, posY, scale, rotation, opacity }

extension PropInfo on Prop {
  String get label => switch (this) {
    Prop.posX => 'Позиция X',
    Prop.posY => 'Позиция Y',
    Prop.scale => 'Масштаб',
    Prop.rotation => 'Поворот',
    Prop.opacity => 'Прозрачность',
  };

  double get min => switch (this) {
    Prop.posX => -1080,
    Prop.posY => -1920,
    Prop.scale => 0,
    Prop.rotation => -360,
    Prop.opacity => 0,
  };

  double get max => switch (this) {
    Prop.posX => 2160,
    Prop.posY => 3840,
    Prop.scale => 4,
    Prop.rotation => 360,
    Prop.opacity => 1,
  };

  String format(double v) => switch (this) {
    Prop.posX || Prop.posY => v.toStringAsFixed(0),
    Prop.scale || Prop.opacity => '${(v * 100).round()}%',
    Prop.rotation => '${v.toStringAsFixed(1)}°',
  };
}

extension InterpInfo on Interp {
  String get label => switch (this) {
    Interp.hold => 'Hold',
    Interp.linear => 'Linear',
    Interp.easeIn => 'Ease in',
    Interp.easeOut => 'Ease out',
    Interp.easeInOut => 'Ease in-out',
    Interp.custom => 'Кривая',
  };
}

/// CSS-style cubic Bezier easing through (0,0), (x1,y1), (x2,y2), (1,1).
class CubicBezier {
  final double x1, y1, x2, y2;
  const CubicBezier(this.x1, this.y1, this.x2, this.y2);

  static const linear = CubicBezier(0, 0, 1, 1);
  static const easeIn = CubicBezier(0.42, 0, 1, 1);
  static const easeOut = CubicBezier(0, 0, 0.58, 1);
  static const easeInOut = CubicBezier(0.42, 0, 0.58, 1);

  static double _coord(double t, double p1, double p2) {
    final u = 1 - t;
    return 3 * u * u * t * p1 + 3 * u * t * t * p2 + t * t * t;
  }

  /// Maps linear progress [x] in 0..1 to eased progress.
  double transform(double x) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    // Bisection on the x-curve (monotonic because x1, x2 are clamped to 0..1).
    double lo = 0, hi = 1, t = x;
    for (var i = 0; i < 40; i++) {
      final cx = _coord(t, x1, x2);
      if ((cx - x).abs() < 1e-6) break;
      if (cx < x) {
        lo = t;
      } else {
        hi = t;
      }
      t = (lo + hi) / 2;
    }
    return _coord(t, y1, y2);
  }

  CubicBezier copyWith({double? x1, double? y1, double? x2, double? y2}) =>
      CubicBezier(
        (x1 ?? this.x1).clamp(0.0, 1.0),
        y1 ?? this.y1,
        (x2 ?? this.x2).clamp(0.0, 1.0),
        y2 ?? this.y2,
      );
}

class Keyframe {
  int t; // layer-local microseconds
  double value;
  Interp interp;
  CubicBezier curve; // used when interp == custom

  Keyframe(
    this.t,
    this.value, {
    this.interp = Interp.linear,
    this.curve = CubicBezier.easeInOut,
  });

  Keyframe copy() => Keyframe(t, value, interp: interp, curve: curve);

  CubicBezier get effectiveCurve => switch (interp) {
    Interp.linear || Interp.hold => CubicBezier.linear,
    Interp.easeIn => CubicBezier.easeIn,
    Interp.easeOut => CubicBezier.easeOut,
    Interp.easeInOut => CubicBezier.easeInOut,
    Interp.custom => curve,
  };
}

class AnimProp {
  double base;
  final List<Keyframe> keys; // sorted by t, unique t

  AnimProp(this.base, [List<Keyframe>? keys]) : keys = keys ?? [];

  bool get animated => keys.isNotEmpty;

  AnimProp copy() => AnimProp(base, keys.map((k) => k.copy()).toList());

  double valueAt(int t) {
    if (keys.isEmpty) return base;
    if (t <= keys.first.t) return keys.first.value;
    if (t >= keys.last.t) return keys.last.value;
    for (var i = 0; i < keys.length - 1; i++) {
      final a = keys[i], b = keys[i + 1];
      if (t >= a.t && t < b.t) {
        if (a.interp == Interp.hold) return a.value;
        final p = (t - a.t) / (b.t - a.t);
        final e = a.effectiveCurve.transform(p);
        return a.value + (b.value - a.value) * e;
      }
    }
    return keys.last.value;
  }

  Keyframe? keyAt(int t, {int tolerance = 0}) {
    for (final k in keys) {
      if ((k.t - t).abs() <= tolerance) return k;
    }
    return null;
  }

  /// Sets a value at [t]: writes a keyframe when animated, else the base value.
  void setAt(int t, double v, {int tolerance = 0}) {
    if (!animated) {
      base = v;
      return;
    }
    final existing = keyAt(t, tolerance: tolerance);
    if (existing != null) {
      existing.value = v;
    } else {
      insertKey(Keyframe(t, v));
    }
  }

  void insertKey(Keyframe k) {
    keys.removeWhere((e) => e.t == k.t);
    // New keys inherit the interpolation of the segment they split.
    final prev = keys.lastWhere(
      (e) => e.t < k.t,
      orElse: () => Keyframe(-1, 0, interp: Interp.linear),
    );
    if (prev.t >= 0) {
      k.interp = prev.interp;
      k.curve = prev.curve;
    }
    keys.add(k);
    keys.sort((a, b) => a.t.compareTo(b.t));
  }

  /// Removes the key at [t]. When the last key goes, the property becomes
  /// static and keeps that key's value.
  void removeKeyAt(int t, {int tolerance = 0}) {
    final k = keyAt(t, tolerance: tolerance);
    if (k == null) return;
    keys.remove(k);
    if (keys.isEmpty) base = k.value;
  }
}

int _idCounter = 0;
String newId() => 'l${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

class Layer {
  final String id;
  String name;
  LayerType type;
  int start; // project microseconds
  int duration; // microseconds
  bool visible;
  bool locked;
  final Map<Prop, AnimProp> props;

  // Content
  String text;
  double fontSize;
  Color color;
  Color color2; // gradient end / placeholder media tint
  ShapeKind shape;
  double width, height; // shape/media size in project px

  Layer({
    String? id,
    required this.name,
    required this.type,
    required this.start,
    required this.duration,
    this.visible = true,
    this.locked = false,
    Map<Prop, AnimProp>? props,
    this.text = '',
    this.fontSize = 120,
    this.color = const Color(0xFF55C7B5),
    this.color2 = const Color(0xFF24DCC5),
    this.shape = ShapeKind.rect,
    this.width = 600,
    this.height = 600,
  }) : id = id ?? newId(),
       props = props ?? defaultProps();

  static Map<Prop, AnimProp> defaultProps({double x = 540, double y = 960}) => {
    Prop.posX: AnimProp(x),
    Prop.posY: AnimProp(y),
    Prop.scale: AnimProp(1),
    Prop.rotation: AnimProp(0),
    Prop.opacity: AnimProp(1),
  };

  int get end => start + duration;

  bool get isVisual => type != LayerType.audio;

  bool get animated => props.values.any((p) => p.animated);

  bool activeAt(int t) => t >= start && t < end;

  double valueAt(Prop p, int projectTime) =>
      props[p]!.valueAt(projectTime - start);

  /// All keyframe times (layer-local), merged across properties.
  List<int> get keyTimes {
    final s = <int>{};
    for (final p in props.values) {
      for (final k in p.keys) {
        s.add(k.t);
      }
    }
    return s.toList()..sort();
  }

  Layer copy({bool newIdentity = false}) => Layer(
    id: newIdentity ? null : id,
    name: name,
    type: type,
    start: start,
    duration: duration,
    visible: visible,
    locked: locked,
    props: props.map((k, v) => MapEntry(k, v.copy())),
    text: text,
    fontSize: fontSize,
    color: color,
    color2: color2,
    shape: shape,
    width: width,
    height: height,
  );
}

class Project {
  String name;
  int width, height, fps;
  Color background;

  /// Index 0 is the TOP layer (drawn last), matching the timeline order.
  final List<Layer> layers;

  Project({
    required this.name,
    this.width = 1080,
    this.height = 1920,
    this.fps = 30,
    this.background = const Color(0xFF000000),
    List<Layer>? layers,
  }) : layers = layers ?? [];

  int get frameUs => usPerSecond ~/ fps;

  int get duration => layers.isEmpty
      ? 5 * usPerSecond
      : layers.map((l) => l.end).reduce(math.max);

  Project copy() => Project(
    name: name,
    width: width,
    height: height,
    fps: fps,
    background: background,
    layers: layers.map((l) => l.copy()).toList(),
  );

  Layer? byId(String? id) {
    if (id == null) return null;
    for (final l in layers) {
      if (l.id == id) return l;
    }
    return null;
  }
}

/// HH:MM:SS:FF timecode.
String timecode(int us, int fps) {
  final totalFrames = (us * fps / usPerSecond).floor();
  final f = totalFrames % fps;
  final s = (totalFrames ~/ fps) % 60;
  final m = (totalFrames ~/ (fps * 60)) % 60;
  final h = totalFrames ~/ (fps * 3600);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(s)}:${two(f)}';
}

String shortDuration(int us) {
  final s = us / usPerSecond;
  return s < 60
      ? '${s.toStringAsFixed(1)} с'
      : '${s ~/ 60}:${(s % 60).floor().toString().padLeft(2, '0')}';
}
