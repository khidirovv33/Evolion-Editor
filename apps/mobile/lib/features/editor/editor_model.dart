// Read-only helpers over the project document (schema v1, PROJECT_MODEL §4–5).
// The editor never edits this JSON: it reads it to build operations and to
// draw the timeline; every change goes through the engine.
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:material_ui/material_ui.dart' show Matrix4;

/// New ULID-shaped id: 10 chars of millisecond time + 16 random chars,
/// Crockford base32 (matches the schema pattern `^[0-7][0-9A-HJKMNP-TV-Z]{25}$`).
String newUlid() {
  const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  var t = DateTime.now().millisecondsSinceEpoch;
  final head = List.filled(10, '0');
  for (var i = 9; i >= 0; i--) {
    head[i] = alphabet[t & 31];
    t >>= 5;
  }
  return head.join() +
      List.generate(16, (_) => alphabet[_rng.nextInt(32)]).join();
}

final _rng = math.Random.secure();

/// Every `id` inside [node] (layer, nested layers, keyframes, effects, masks).
/// References (`parentId`, `assetId`) are not ids of the subtree.
Set<String> collectIds(Object? node, [Set<String>? into]) {
  final out = into ?? <String>{};
  if (node is Map) {
    final id = node['id'];
    if (id is String) out.add(id);
    for (final v in node.values) {
      collectIds(v, out);
    }
  } else if (node is List) {
    for (final v in node) {
      collectIds(v, out);
    }
  }
  return out;
}

/// `newIds` for `layer.duplicate` / `layer.split` (PROJECT_MODEL §9.1).
Map<String, String> newIdsFor(Map<String, dynamic> layer) => {
  for (final id in collectIds(layer)) id: newUlid(),
};

/// One timeline row: a layer of the main composition, groups flattened.
class LayerRow {
  LayerRow(this.layer, this.depth, this.parentOffset);

  final Map<String, dynamic> layer;
  final int depth;

  /// Composition time of the parent container's zero (sum of group offsets).
  final int parentOffset;

  String get id => layer['id'] as String;
  String get name => layer['name'] as String;
  String get kind => layer['kind'] as String;
  bool get visible => layer['visible'] as bool? ?? true;
  bool get locked => layer['locked'] as bool? ?? false;
  Map<String, dynamic> get time => layer['time'] as Map<String, dynamic>;
  int get offset => time['offset'] as int;
  int get inPoint => time['in'] as int;
  int get outPoint => time['out'] as int;

  /// Composition time of layer-local zero.
  int get origin => parentOffset + offset;
  int get start => origin + inPoint;
  int get end => origin + outPoint;

  /// Keyframe times of all animated properties, composition time.
  late final List<int> keyTimes = [
    for (final t in localKeyTimes(layer)) origin + t,
  ];
}

/// Flattens [layers] (index 0 = top) into timeline rows.
List<LayerRow> flattenLayers(
  List<dynamic> layers, {
  int depth = 0,
  int parentOffset = 0,
}) {
  final out = <LayerRow>[];
  for (final l in layers.cast<Map<String, dynamic>>()) {
    final row = LayerRow(l, depth, parentOffset);
    out.add(row);
    if (l['kind'] == 'group' && l['layers'] is List) {
      out.addAll(
        flattenLayers(
          l['layers'] as List,
          depth: depth + 1,
          parentOffset: row.origin,
        ),
      );
    }
  }
  return out;
}

/// Dotted paths of the animated properties of [layer] (not of nested layers).
List<String> animatedProps(Map<String, dynamic> layer) {
  final out = <String>[];
  void walk(Map<String, dynamic> m, String prefix) {
    for (final e in m.entries) {
      if (e.key == 'layers' || e.key == 'keys') continue;
      final v = e.value;
      if (v is Map<String, dynamic>) {
        final path = prefix.isEmpty ? e.key : '$prefix.${e.key}';
        if (v['keys'] is List) {
          out.add(path);
        } else {
          walk(v, path);
        }
      }
    }
  }

  walk(layer, '');
  return out;
}

/// Sorted unique layer-local times of every keyframe of [layer].
List<int> localKeyTimes(Map<String, dynamic> layer) {
  final set = <int>{};
  for (final p in animatedProps(layer)) {
    for (final k in keysOf(propAt(layer, p))) {
      set.add(k['t'] as int);
    }
  }
  return set.toList()..sort();
}

/// The property object (`{value}` or `{keys}`) at a dotted [path].
Map<String, dynamic>? propAt(Map<String, dynamic> layer, String path) {
  Object? cur = layer;
  for (final part in path.split('.')) {
    if (cur is! Map) return null;
    cur = cur[part];
  }
  return cur is Map<String, dynamic> ? cur : null;
}

List<Map<String, dynamic>> keysOf(Map<String, dynamic>? prop) {
  final keys = prop?['keys'];
  return keys is List ? keys.cast<Map<String, dynamic>>() : const [];
}

/// The key within [tolerance] ticks of [local], if any.
Map<String, dynamic>? keyNear(
  List<Map<String, dynamic>> keys,
  int local,
  int tolerance,
) {
  // The nearest key wins (off-frame keys can share one tolerance window).
  Map<String, dynamic>? best;
  var bestD = tolerance + 1;
  for (final k in keys) {
    final d = ((k['t'] as int) - local).abs();
    if (d < bestD) {
      best = k;
      bestD = d;
    }
  }
  return best;
}

/// Index of the key that starts the segment under [local] (its `interp`
/// shapes the motion there), or null without keys.
int? segmentIndex(List<Map<String, dynamic>> keys, int local, int tolerance) {
  if (keys.isEmpty) return null;
  var i = 0;
  for (var j = 0; j < keys.length; j++) {
    if ((keys[j]['t'] as int) <= local + tolerance) i = j;
  }
  if (keys.length > 1 && i == keys.length - 1) i = keys.length - 2;
  return i;
}

List<double> numList(Object? v) => v is num
    ? [v.toDouble()]
    : [for (final x in v as List) (x as num).toDouble()];

/// Cubic-bezier easing (same definition as the engine's evaluator).
double bezierEase(List<double> e, double p) {
  if (p <= 0) return 0;
  if (p >= 1) return 1;
  double bx(double s) =>
      3 * (1 - s) * (1 - s) * s * e[0] + 3 * (1 - s) * s * s * e[2] + s * s * s;
  double by(double s) =>
      3 * (1 - s) * (1 - s) * s * e[1] + 3 * (1 - s) * s * s * e[3] + s * s * s;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 48; i++) {
    final mid = (lo + hi) / 2;
    if (bx(mid) < p) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return by((lo + hi) / 2);
}

/// Value of a numeric property at layer-local [t] (for values `evaluate`
/// does not report, e.g. text size or shape size). Colour is interpolated
/// linearly in sRGB here: good enough for the wireframe preview.
List<double>? sampleProp(Map<String, dynamic>? prop, int t) {
  if (prop == null) return null;
  final keys = keysOf(prop);
  if (keys.isEmpty) {
    final v = prop['value'];
    return v is num || v is List ? numList(v) : null;
  }
  if (keys.first['v'] is String) return null;
  if (t <= (keys.first['t'] as int)) return numList(keys.first['v']);
  if (t >= (keys.last['t'] as int)) return numList(keys.last['v']);
  var i = 0;
  while ((keys[i + 1]['t'] as int) <= t) {
    i++;
  }
  final a = keys[i], b = keys[i + 1];
  final interp = a['interp'] as String? ?? 'linear';
  final va = numList(a['v']), vb = numList(b['v']);
  if (interp == 'hold') return va;
  final p = (t - (a['t'] as int)) / ((b['t'] as int) - (a['t'] as int));
  final e = interp == 'bezier' ? bezierEase(numList(a['ease']), p) : p;
  return [for (var j = 0; j < va.length; j++) va[j] + (vb[j] - va[j]) * e];
}

/// String value of an animatable string property (text content) at [t].
String? sampleString(Map<String, dynamic>? prop, int t) {
  if (prop == null) return null;
  final keys = keysOf(prop);
  if (keys.isEmpty) return prop['value'] as String?;
  var v = keys.first['v'] as String?;
  for (final k in keys) {
    if ((k['t'] as int) <= t) v = k['v'] as String?;
  }
  return v;
}

/// 2D affine `[a, b, c, d, e, f]`: x' = a·x + c·y + e, y' = b·x + d·y + f.
class Affine {
  const Affine(this.a, this.b, this.c, this.d, this.e, this.f);
  factory Affine.of(List<double> m) =>
      Affine(m[0], m[1], m[2], m[3], m[4], m[5]);

  static const identity = Affine(1, 0, 0, 1, 0, 0);

  final double a, b, c, d, e, f;

  double get det => a * d - b * c;

  Offset apply(Offset p) =>
      Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f);

  /// Applies only the linear part (for deltas).
  Offset applyLinear(Offset p) =>
      Offset(a * p.dx + c * p.dy, b * p.dx + d * p.dy);

  Affine operator *(Affine n) => Affine(
    a * n.a + c * n.b,
    b * n.a + d * n.b,
    a * n.c + c * n.d,
    b * n.c + d * n.d,
    a * n.e + c * n.f + e,
    b * n.e + d * n.f + f,
  );

  Affine? inverse() {
    final k = det;
    if (k.abs() < 1e-12) return null;
    return Affine(
      d / k,
      -b / k,
      -c / k,
      a / k,
      (c * f - d * e) / k,
      (b * e - a * f) / k,
    );
  }

  Matrix4 toMatrix4() =>
      Matrix4(a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1);
}

/// Linear part of the layer's own transform R(rotation)·S(scale), used to
/// recover the parent's matrix from the evaluated world matrix.
Affine localLinear(double rotationDeg, List<double> scale) {
  final r = rotationDeg * math.pi / 180;
  final cs = math.cos(r), sn = math.sin(r);
  return Affine(
    cs * scale[0],
    sn * scale[0],
    -sn * scale[1],
    cs * scale[1],
    0,
    0,
  );
}
