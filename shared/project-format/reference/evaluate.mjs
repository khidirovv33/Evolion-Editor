// Reference evaluator: executable specification of PROJECT_MODEL.md §5–6.
// Slow and simple on purpose. Native engines must match its output
// (tolerance 1e-6) on the shared test vectors in ../vectors.

export const TICKS_PER_SECOND = 705_600_000;

// ------------------------------------------------------------------ easing

/** Cubic Bezier easing through (0,0),(x1,y1),(x2,y2),(1,1); x in 0..1. */
export function bezierEase([x1, y1, x2, y2], p) {
  if (p <= 0) return 0;
  if (p >= 1) return 1;
  const bx = (s) => 3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s;
  const by = (s) => 3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s;
  // x(s) is monotonic for x1, x2 in [0, 1]: plain bisection to full precision.
  let lo = 0;
  let hi = 1;
  for (let i = 0; i < 64; i++) {
    const mid = (lo + hi) / 2;
    if (bx(mid) < p) lo = mid;
    else hi = mid;
  }
  return by((lo + hi) / 2);
}

// ------------------------------------------------------------------ colour

const toLinear = (c) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);
const toSrgb = (c) => (c <= 0.0031308 ? c * 12.92 : 1.055 * c ** (1 / 2.4) - 0.055);

// ------------------------------------------------------------------ tracks

const lerp = (a, b, e) => a + (b - a) * e;

/**
 * Evaluates an animatable property at layer-local time t.
 * kind: 'scalar' | 'vec' | 'color'.
 */
export function evalProp(prop, t, kind = 'scalar', fallback = 0) {
  if (prop === undefined) return fallback;
  if (!prop.keys) return prop.value;
  const k = prop.keys;
  if (t <= k[0].t) return k[0].v;
  const last = k[k.length - 1];
  if (t >= last.t) return last.v;
  let i = 0;
  while (!(t >= k[i].t && t < k[i + 1].t)) i++;
  const a = k[i];
  const b = k[i + 1];
  const interp = a.interp ?? 'linear';
  if (interp === 'hold') return a.v;
  const p = (t - a.t) / (b.t - a.t);
  const e = interp === 'bezier' ? bezierEase(a.ease, p) : p;
  if (kind === 'scalar') return lerp(a.v, b.v, e);
  if (kind === 'vec') return a.v.map((x, j) => lerp(x, b.v[j], e));
  // colour: RGB in linear light, alpha linear
  return a.v.map((x, j) =>
    j === 3 ? lerp(x, b.v[j], e) : toSrgb(lerp(toLinear(x), toLinear(b.v[j]), e)),
  );
}

// ------------------------------------------------------------------ matrices
// Affine 2D [a, b, c, d, e, f]: x' = a·x + c·y + e, y' = b·x + d·y + f.

export const IDENTITY = [1, 0, 0, 1, 0, 0];

export function mul(m, n) {
  return [
    m[0] * n[0] + m[2] * n[1],
    m[1] * n[0] + m[3] * n[1],
    m[0] * n[2] + m[2] * n[3],
    m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4],
    m[1] * n[4] + m[3] * n[5] + m[5],
  ];
}

const DEG = Math.PI / 180;

/** T(position) · R(rotation) · Skew · S(scale) · T(−anchor). Rotation clockwise (y down). */
export function localMatrix({ anchor, position, scale, rotation, skew, skewAxis }) {
  const rot = (deg) => {
    const c = Math.cos(deg * DEG);
    const s = Math.sin(deg * DEG);
    return [c, s, -s, c, 0, 0];
  };
  let m = [1, 0, 0, 1, position[0], position[1]];
  m = mul(m, rot(rotation));
  if (skew !== 0) {
    // Shear along skewAxis: R(axis) · Shear(tan(skew)) · R(−axis)
    m = mul(m, rot(skewAxis));
    m = mul(m, [1, 0, -Math.tan(skew * DEG), 1, 0, 0]);
    m = mul(m, rot(-skewAxis));
  }
  m = mul(m, [scale[0], 0, 0, scale[1], 0, 0]);
  m = mul(m, [1, 0, 0, 1, -anchor[0], -anchor[1]]);
  return m;
}

// ------------------------------------------------------------------ scene

function transformAt(layer, local) {
  const tr = layer.transform;
  return {
    anchor: evalProp(tr.anchor, local, 'vec'),
    position: evalProp(tr.position, local, 'vec'),
    scale: evalProp(tr.scale, local, 'vec'),
    rotation: evalProp(tr.rotation, local),
    opacity: evalProp(tr.opacity, local),
    skew: evalProp(tr.skew, local, 'scalar', 0),
    skewAxis: evalProp(tr.skewAxis, local, 'scalar', 0),
  };
}

function colorOf(layer, local) {
  if (layer.kind === 'text') return evalProp(layer.text.color, local, 'color');
  if (layer.kind === 'solid') return evalProp(layer.color, local, 'color');
  return undefined;
}

/**
 * Evaluates every layer of a composition at composition time T.
 * Returns Map(id → { active, local, anchor, position, scale, rotation, opacity, world, color? }).
 */
export function evaluateComposition(comp, T) {
  const out = new Map();

  const visit = (layers, parentTime, groupWorld, groupActive) => {
    const byId = new Map(layers.map((l) => [l.id, l]));
    const locals = new Map();
    const worlds = new Map();

    const localTime = (l) => parentTime - l.time.offset;
    const valuesOf = (l) => {
      if (!locals.has(l.id)) locals.set(l.id, transformAt(l, localTime(l)));
      return locals.get(l.id);
    };
    const worldOf = (l) => {
      if (worlds.has(l.id)) return worlds.get(l.id);
      const own = localMatrix(valuesOf(l));
      const parent = l.parentId !== undefined ? byId.get(l.parentId) : undefined;
      const w = mul(parent ? worldOf(parent) : groupWorld, own);
      worlds.set(l.id, w);
      return w;
    };

    for (const l of layers) {
      const local = localTime(l);
      const active = groupActive && l.visible && local >= l.time.in && local < l.time.out;
      const v = valuesOf(l);
      const rec = {
        active,
        local,
        anchor: v.anchor,
        position: v.position,
        scale: v.scale,
        rotation: v.rotation,
        opacity: v.opacity,
        world: worldOf(l),
      };
      const color = colorOf(l, local);
      if (color !== undefined) rec.color = color;
      out.set(l.id, rec);
      if (l.kind === 'group') visit(l.layers, local, rec.world, active);
    }
  };

  visit(comp.layers, T, IDENTITY, true);
  return out;
}
