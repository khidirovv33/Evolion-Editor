// Dart port of shared/project-format/reference/evaluate.mjs (PROJECT_MODEL
// §5–6). Used by FakeEngine.evaluate; the C++ engine must produce the same
// values (shared vectors, tolerance 1e-6).
import 'dart:math' as math;

import 'api.dart';

double bezierEase(List<double> e, double p) {
  if (p <= 0) return 0;
  if (p >= 1) return 1;
  final x1 = e[0], y1 = e[1], x2 = e[2], y2 = e[3];
  double bx(double s) =>
      3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s;
  double by(double s) =>
      3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s;
  var lo = 0.0, hi = 1.0;
  for (var i = 0; i < 64; i++) {
    final mid = (lo + hi) / 2;
    if (bx(mid) < p) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return by((lo + hi) / 2);
}

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
double _toSrgb(double c) =>
    c <= 0.0031308 ? c * 12.92 : 1.055 * math.pow(c, 1 / 2.4) - 0.055;

enum _Kind { scalar, vec, color }

List<double> _list(Object? v) => [
  for (final x in v! as List) (x as num).toDouble(),
];

/// Evaluates a property at layer-local time [t]. Returns a list (length 1 for scalars).
List<double> _evalProp(Object? prop, int t, _Kind kind, {double fallback = 0}) {
  if (prop == null) return [fallback];
  final p = prop as Map<String, dynamic>;
  List<double> value(Object? v) => v is num ? [v.toDouble()] : _list(v);
  final keys = p['keys'] as List?;
  if (keys == null) return value(p['value']);
  final first = keys.first as Map<String, dynamic>,
      last = keys.last as Map<String, dynamic>;
  if (t <= (first['t'] as num)) return value(first['v']);
  if (t >= (last['t'] as num)) return value(last['v']);
  var i = 0;
  while (!(t >= ((keys[i] as Map)['t'] as num) &&
      t < ((keys[i + 1] as Map)['t'] as num))) {
    i++;
  }
  final a = keys[i] as Map<String, dynamic>,
      b = keys[i + 1] as Map<String, dynamic>;
  final interp = (a['interp'] as String?) ?? 'linear';
  if (interp == 'hold') return value(a['v']);
  final at = (a['t'] as num).toInt(), bt = (b['t'] as num).toInt();
  final pr = (t - at) / (bt - at);
  final e = interp == 'bezier' ? bezierEase(_list(a['ease']), pr) : pr;
  final va = value(a['v']), vb = value(b['v']);
  return [
    for (var j = 0; j < va.length; j++)
      kind == _Kind.color && j < 3
          ? _toSrgb(
              _toLinear(va[j]) + (_toLinear(vb[j]) - _toLinear(va[j])) * e,
            )
          : va[j] + (vb[j] - va[j]) * e,
  ];
}

List<double> mulAffine(List<double> m, List<double> n) => [
  m[0] * n[0] + m[2] * n[1],
  m[1] * n[0] + m[3] * n[1],
  m[0] * n[2] + m[2] * n[3],
  m[1] * n[2] + m[3] * n[3],
  m[0] * n[4] + m[2] * n[5] + m[4],
  m[1] * n[4] + m[3] * n[5] + m[5],
];

const _identity = [1.0, 0.0, 0.0, 1.0, 0.0, 0.0];

List<double> _rot(double deg) {
  final r = deg * math.pi / 180;
  return [math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0];
}

/// Evaluates the main composition of [doc] at composition time [t].
Map<String, EvaluatedLayer> evaluateDocument(Map<String, dynamic> doc, int t) {
  final mainId = doc['mainCompositionId'];
  final comp = (doc['compositions'] as List)
      .cast<Map<String, dynamic>>()
      .firstWhere((c) => c['id'] == mainId);
  final out = <String, EvaluatedLayer>{};

  void visit(
    List<dynamic> layers,
    int parentTime,
    List<double> groupWorld,
    bool groupActive,
  ) {
    final byId = {
      for (final l in layers.cast<Map<String, dynamic>>()) l['id'] as String: l,
    };
    final worlds = <String, List<double>>{};

    List<double> worldOf(Map<String, dynamic> l, [Set<String>? seen]) {
      final id = l['id'] as String;
      final cached = worlds[id];
      if (cached != null) return cached;
      final local = parentTime - ((l['time'] as Map)['offset'] as num).toInt();
      final tr = l['transform'] as Map<String, dynamic>;
      final anchor = _evalProp(tr['anchor'], local, _Kind.vec);
      final position = _evalProp(tr['position'], local, _Kind.vec);
      final scale = _evalProp(tr['scale'], local, _Kind.vec);
      final rotation = _evalProp(tr['rotation'], local, _Kind.scalar)[0];
      final skew = _evalProp(tr['skew'], local, _Kind.scalar)[0];
      final skewAxis = _evalProp(tr['skewAxis'], local, _Kind.scalar)[0];
      var m = [1.0, 0.0, 0.0, 1.0, position[0], position[1]];
      m = mulAffine(m, _rot(rotation));
      if (skew != 0) {
        m = mulAffine(m, _rot(skewAxis));
        m = mulAffine(m, [1, 0, -math.tan(skew * math.pi / 180), 1, 0, 0]);
        m = mulAffine(m, _rot(-skewAxis));
      }
      m = mulAffine(m, [scale[0], 0, 0, scale[1], 0, 0]);
      m = mulAffine(m, [1, 0, 0, 1, -anchor[0], -anchor[1]]);
      final parentId = l['parentId'] as String?;
      final parent = parentId == null ? null : byId[parentId];
      final visiting = seen ?? <String>{};
      if (parent != null && !visiting.add(id)) {
        throw EngineException(
          EvoStatus.invalidOperation,
          'parenting cycle at $id',
        );
      }
      final w = mulAffine(
        parent != null ? worldOf(parent, visiting) : groupWorld,
        m,
      );
      worlds[id] = w;
      return w;
    }

    for (final l in layers.cast<Map<String, dynamic>>()) {
      final time = l['time'] as Map<String, dynamic>;
      final local = parentTime - (time['offset'] as num).toInt();
      final active =
          groupActive &&
          (l['visible'] as bool? ?? true) &&
          local >= (time['in'] as num) &&
          local < (time['out'] as num);
      final tr = l['transform'] as Map<String, dynamic>;
      List<double>? color;
      if (l['kind'] == 'text') {
        color = _evalProp((l['text'] as Map)['color'], local, _Kind.color);
      } else if (l['kind'] == 'solid') {
        color = _evalProp(l['color'], local, _Kind.color);
      }
      final world = worldOf(l);
      out[l['id'] as String] = EvaluatedLayer(
        active: active,
        local: local,
        anchor: _evalProp(tr['anchor'], local, _Kind.vec),
        position: _evalProp(tr['position'], local, _Kind.vec),
        scale: _evalProp(tr['scale'], local, _Kind.vec),
        rotation: _evalProp(tr['rotation'], local, _Kind.scalar)[0],
        opacity: _evalProp(tr['opacity'], local, _Kind.scalar)[0],
        world: world,
        color: color,
      );
      if (l['kind'] == 'group') {
        visit(l['layers'] as List, local, world, active);
      }
    }
  }

  visit(comp['layers'] as List, t, _identity, true);
  return out;
}
