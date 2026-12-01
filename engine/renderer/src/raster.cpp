// Coverage rasterizer (signed-area accumulation, non-zero rule), paints and
// the 16 blend modes (W3C Compositing and Blending Level 1).
#include <algorithm>
#include <cmath>

#include "internal.h"

namespace evo::render::detail {

IRect unite(const IRect& a, const IRect& b) {
  if (a.empty()) return b;
  if (b.empty()) return a;
  return {std::min(a.x0, b.x0), std::min(a.y0, b.y0), std::max(a.x1, b.x1), std::max(a.y1, b.y1)};
}

IRect intersect(const IRect& a, const IRect& b) {
  IRect r{std::max(a.x0, b.x0), std::max(a.y0, b.y0), std::min(a.x1, b.x1), std::min(a.y1, b.y1)};
  if (r.empty()) return {};
  return r;
}

Shape toDevice(const Path& p, const Affine& m) {
  Shape s;
  for (const Polyline& pl : p) {
    if (pl.pts.size() < 2) continue;
    std::vector<Pt> ring;
    ring.reserve(pl.pts.size());
    bool ok = true;
    for (const Pt& q : pl.pts) {
      const Pt d = apply(m, q);
      if (!std::isfinite(d.x) || !std::isfinite(d.y)) {
        ok = false;
        break;
      }
      s.minx = std::min(s.minx, d.x);
      s.miny = std::min(s.miny, d.y);
      s.maxx = std::max(s.maxx, d.x);
      s.maxy = std::max(s.maxy, d.y);
      ring.push_back(d);
    }
    if (ok) s.rings.push_back(std::move(ring));
  }
  return s;
}

bool containsPoint(const Shape& s, Pt p) {
  if (s.empty() || p.x < s.minx || p.x > s.maxx || p.y < s.miny || p.y > s.maxy) return false;
  int wind = 0;
  for (const auto& r : s.rings) {
    for (size_t i = 0, n = r.size(); i < n; ++i) {
      const Pt a = r[i], b = r[(i + 1) % n];
      if (a.y <= p.y) {
        if (b.y > p.y && cross(b - a, p - a) > 0) ++wind;
      } else if (b.y <= p.y && cross(b - a, p - a) < 0) {
        --wind;
      }
    }
  }
  return wind != 0;
}

namespace {

// Accumulates the signed area of one line (x in [0, W], y in [0, H]) into
// rows of `stride` floats: after a prefix sum along each row, a pixel holds
// its winding-weighted coverage (font-rs / stb_truetype v2 technique).
void accumulate(float* acc, int stride, int H, Pt p0, Pt p1) {
  const double W = stride - 2;
  if (p0.y == p1.y) return;
  double dir = 1;
  if (p0.y > p1.y) {
    std::swap(p0, p1);
    dir = -1;
  }
  const double dxdy = (p1.x - p0.x) / (p1.y - p0.y);
  double x = p0.x;
  const int yStart = std::max(0, int(std::floor(p0.y)));
  const int yEnd = std::min(H, int(std::ceil(p1.y)));
  for (int y = yStart; y < yEnd; ++y) {
    float* row = acc + size_t(y) * size_t(stride);
    const double dy = std::min(y + 1.0, p1.y) - std::max(double(y), p0.y);
    const double xnext = std::clamp(x + dxdy * dy, 0.0, W);
    const double d = dy * dir;
    const double x0 = std::min(x, xnext), x1 = std::max(x, xnext);
    const double x0floor = std::floor(x0);
    const int x0i = int(x0floor);
    const double x1ceil = std::ceil(x1);
    const int x1i = int(x1ceil);
    if (x1i <= x0i + 1) {
      const double xmf = 0.5 * (x + xnext) - x0floor;
      row[x0i] += float(d - d * xmf);
      row[x0i + 1] += float(d * xmf);
    } else {
      const double s = 1 / (x1 - x0);
      const double x0f = x0 - x0floor;
      const double a0 = 0.5 * s * (1 - x0f) * (1 - x0f);
      const double x1f = x1 - x1ceil + 1;
      const double am = 0.5 * s * x1f * x1f;
      row[x0i] += float(d * a0);
      if (x1i == x0i + 2) {
        row[x0i + 1] += float(d * (1 - a0 - am));
      } else {
        const double a1 = s * (1.5 - x0f);
        row[x0i + 1] += float(d * (a1 - a0));
        for (int xi = x0i + 2; xi < x1i - 1; ++xi) row[xi] += float(d * s);
        const double a2 = a1 + (x1i - x0i - 3) * s;
        row[x1i - 1] += float(d * (1 - a2 - am));
      }
      row[x1i] += float(d * am);
    }
    x = xnext;
  }
}

// Clips a line to 0 <= y <= H, splits it where it crosses x = 0 and x = W and
// clamps x (parts left of the box become vertical lines at x = 0, which is
// exactly what the accumulation needs).
void edge(float* acc, int stride, int W, int H, Pt a, Pt b) {
  if (a.y == b.y) return;
  if ((a.y <= 0 && b.y <= 0) || (a.y >= H && b.y >= H)) return;
  auto atY = [](Pt p, Pt q, double y) {
    const double t = (y - p.y) / (q.y - p.y);
    return Pt{p.x + (q.x - p.x) * t, y};
  };
  if (a.y < 0) a = atY(a, b, 0);
  else if (b.y < 0) b = atY(b, a, 0);
  if (a.y > H) a = atY(a, b, H);
  else if (b.y > H) b = atY(b, a, H);

  double ts[4] = {0, 0, 0, 1};
  int n = 1;
  const double dx = b.x - a.x;
  if (dx != 0) {
    for (const double bound : {0.0, double(W)}) {
      const double t = (bound - a.x) / dx;
      if (t > 0 && t < 1) ts[n++] = t;
    }
  }
  ts[n] = 1;
  std::sort(ts + 1, ts + n);
  for (int i = 0; i < n; ++i) {
    Pt p{a.x + dx * ts[i], a.y + (b.y - a.y) * ts[i]};
    Pt q{a.x + dx * ts[i + 1], a.y + (b.y - a.y) * ts[i + 1]};
    if (i == n - 1) q = b;
    p.x = std::clamp(p.x, 0.0, double(W));
    q.x = std::clamp(q.x, 0.0, double(W));
    accumulate(acc, stride, H, p, q);
  }
}

int floorClamp(double v) { return int(std::floor(std::clamp(v, -1e8, 1e8))); }
int ceilClamp(double v) { return int(std::ceil(std::clamp(v, -1e8, 1e8))); }

}  // namespace

void rasterize(const Shape& s, const IRect& clip, Mask& m, std::vector<float>& acc) {
  m.cov.clear();
  m.r = {};
  if (s.empty()) return;
  const IRect r = intersect(clip, {floorClamp(s.minx), floorClamp(s.miny), ceilClamp(s.maxx), ceilClamp(s.maxy)});
  if (r.empty()) return;
  m.r = r;
  const int W = r.w(), H = r.h(), stride = W + 2;
  acc.assign(size_t(stride) * size_t(H), 0.f);
  for (const auto& ring : s.rings) {
    const size_t n = ring.size();
    for (size_t i = 0; i < n; ++i) {
      const Pt a{ring[i].x - r.x0, ring[i].y - r.y0};
      const Pt b{ring[(i + 1) % n].x - r.x0, ring[(i + 1) % n].y - r.y0};
      edge(acc.data(), stride, W, H, a, b);
    }
  }
  m.cov.resize(size_t(W) * size_t(H));
  for (int y = 0; y < H; ++y) {
    const float* row = acc.data() + size_t(y) * size_t(stride);
    float* out = m.cov.data() + size_t(y) * size_t(W);
    float sum = 0;
    for (int x = 0; x < W; ++x) {
      sum += row[x];
      out[x] = std::min(1.f, std::abs(sum));
    }
  }
}

// ------------------------------------------------------------------ paint

Px Paint::at(double x, double y) const {
  if (kind == Solid || lut.size() < 256) return color;
  const Pt p = apply(inv, {x, y});
  double t;
  const Pt v = end - start;
  if (kind == Linear) {
    const double vv = dot(v, v);
    t = vv > 1e-12 ? dot(p - start, v) / vv : 1;
  } else {
    const double r = std::sqrt(dot(v, v));
    t = r > 1e-9 ? std::sqrt(dot(p - start, p - start)) / r : 1;
  }
  if (!(t > 0)) return lut[0];
  if (t >= 1) return lut[255];
  const double f = t * 255;
  const int i = int(f);
  const float k = float(f - i);
  const Px& a = lut[size_t(i)];
  const Px& b = lut[size_t(i + 1)];
  return {a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k,
          a[3] + (b[3] - a[3]) * k};
}

Blend parseBlend(const std::string& s) {
  static const char* names[] = {"normal",     "multiply",  "screen",     "overlay",   "add",       "darken",
                                "lighten",    "difference", "softLight", "hardLight", "colorDodge", "colorBurn",
                                "hue",        "saturation", "color",     "luminosity"};
  for (int i = 0; i < 16; ++i) {
    if (s == names[i]) return Blend(i);
  }
  return Blend::Normal;
}

// ----------------------------------------------------------------- canvas

void Canvas::init(int width, int height) {
  w = width;
  h = height;
  px.assign(size_t(w) * size_t(h), Px{0, 0, 0, 0});
  dirty = {};
}

void Canvas::clearDirty() {
  for (int y = dirty.y0; y < dirty.y1; ++y) {
    std::fill(px.begin() + (size_t(y) * size_t(w) + size_t(dirty.x0)),
              px.begin() + (size_t(y) * size_t(w) + size_t(dirty.x1)), Px{0, 0, 0, 0});
  }
  dirty = {};
}

void fillMask(Canvas& dst, const Mask& m, const Paint& p, float opacity) {
  if (m.r.empty()) return;
  const int W = m.r.w();
  bool any = false;
  for (int y = m.r.y0; y < m.r.y1; ++y) {
    const float* cov = m.cov.data() + size_t(y - m.r.y0) * size_t(W);
    Px* row = dst.px.data() + size_t(y) * size_t(dst.w);
    for (int x = m.r.x0; x < m.r.x1; ++x) {
      const float c = cov[x - m.r.x0] * opacity;
      if (c <= 0) continue;
      const Px s = p.kind == Paint::Solid ? p.color : p.at(x + 0.5, y + 0.5);
      const float sa = s[3] * c;
      if (sa <= 0) continue;
      any = true;
      Px& d = row[x];
      const float k = 1 - sa;
      for (int i = 0; i < 3; ++i) d[i] = s[i] * c + d[i] * k;
      d[3] = sa + d[3] * k;
    }
  }
  if (any) dst.dirty = unite(dst.dirty, m.r);
}

namespace {

inline float clamp01(float v) { return v < 0 ? 0 : v > 1 ? 1 : v; }

inline float sepBlend(Blend m, float b, float s) {
  switch (m) {
    case Blend::Multiply: return b * s;
    case Blend::Screen: return b + s - b * s;
    case Blend::Overlay:  // HardLight with layers swapped
      return b <= 0.5f ? s * 2 * b : s + (2 * b - 1) - s * (2 * b - 1);
    case Blend::Add: return std::min(1.f, b + s);
    case Blend::Darken: return std::min(b, s);
    case Blend::Lighten: return std::max(b, s);
    case Blend::Difference: return std::abs(b - s);
    case Blend::HardLight: return s <= 0.5f ? b * 2 * s : b + (2 * s - 1) - b * (2 * s - 1);
    case Blend::SoftLight: {
      if (s <= 0.5f) return b - (1 - 2 * s) * b * (1 - b);
      const float d = b <= 0.25f ? ((16 * b - 12) * b + 4) * b : std::sqrt(b);
      return b + (2 * s - 1) * (d - b);
    }
    case Blend::ColorDodge:
      if (b <= 0) return 0;
      if (s >= 1) return 1;
      return std::min(1.f, b / (1 - s));
    case Blend::ColorBurn:
      if (b >= 1) return 1;
      if (s <= 0) return 0;
      return 1 - std::min(1.f, (1 - b) / s);
    default: return s;
  }
}

using C3 = std::array<float, 3>;

inline float lum(const C3& c) { return 0.3f * c[0] + 0.59f * c[1] + 0.11f * c[2]; }

C3 clipColor(C3 c) {
  const float l = lum(c);
  const float n = std::min({c[0], c[1], c[2]});
  const float x = std::max({c[0], c[1], c[2]});
  if (n < 0 && l - n > 1e-9f) {
    for (float& v : c) v = l + (v - l) * l / (l - n);
  }
  if (x > 1 && x - l > 1e-9f) {
    for (float& v : c) v = l + (v - l) * (1 - l) / (x - l);
  }
  return c;
}

C3 setLum(C3 c, float l) {
  const float d = l - lum(c);
  for (float& v : c) v += d;
  return clipColor(c);
}

inline float sat(const C3& c) { return std::max({c[0], c[1], c[2]}) - std::min({c[0], c[1], c[2]}); }

C3 setSat(C3 c, float s) {
  int mx = 0, mn = 0;
  for (int i = 1; i < 3; ++i) {
    if (c[i] > c[mx]) mx = i;
    if (c[i] < c[mn]) mn = i;
  }
  if (mx == mn) return {0, 0, 0};
  const int md = 3 - mx - mn;
  const float range = c[mx] - c[mn];
  C3 out{};
  if (range > 0) {
    out[md] = (c[md] - c[mn]) * s / range;
    out[mx] = s;
  }
  out[mn] = 0;
  return out;
}

C3 nonSepBlend(Blend m, const C3& b, const C3& s) {
  switch (m) {
    case Blend::Hue: return setLum(setSat(s, sat(b)), lum(b));
    case Blend::Saturation: return setLum(setSat(b, sat(s)), lum(b));
    case Blend::Color: return setLum(s, lum(b));
    default: return setLum(b, lum(s));  // Luminosity
  }
}

}  // namespace

void composite(Canvas& dst, const Canvas& src, const IRect& rect, float opacity, Blend mode) {
  const IRect r = intersect(rect, {0, 0, dst.w, dst.h});
  if (r.empty() || opacity <= 0) return;
  const bool nonSep = mode >= Blend::Hue;
  bool any = false;
  for (int y = r.y0; y < r.y1; ++y) {
    const Px* srow = src.px.data() + size_t(y) * size_t(src.w);
    Px* drow = dst.px.data() + size_t(y) * size_t(dst.w);
    for (int x = r.x0; x < r.x1; ++x) {
      const Px& s0 = srow[x];
      const float sa = s0[3] * opacity;
      if (sa <= 0) continue;
      any = true;
      Px& d = drow[x];
      const float da = d[3];
      if (mode == Blend::Normal || da <= 0) {
        const float k = 1 - sa;
        for (int i = 0; i < 3; ++i) d[i] = s0[i] * opacity + d[i] * k;
        d[3] = sa + da * k;
        continue;
      }
      const C3 cs{clamp01(s0[0] / s0[3]), clamp01(s0[1] / s0[3]), clamp01(s0[2] / s0[3])};
      const C3 cb{clamp01(d[0] / da), clamp01(d[1] / da), clamp01(d[2] / da)};
      C3 bl;
      if (nonSep) {
        bl = nonSepBlend(mode, cb, cs);
      } else {
        for (int i = 0; i < 3; ++i) bl[i] = sepBlend(mode, cb[i], cs[i]);
      }
      const float sab = sa * da;
      for (int i = 0; i < 3; ++i) d[i] = cs[i] * sa * (1 - da) + d[i] * (1 - sa) + sab * bl[i];
      d[3] = sa + da - sab;
    }
  }
  if (any) dst.dirty = unite(dst.dirty, r);
}

}  // namespace evo::render::detail
