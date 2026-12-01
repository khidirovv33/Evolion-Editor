// Paths, shapes and stroke outlines (layer space).
#include <algorithm>
#include <cmath>

#include "internal.h"

namespace evo::render::detail {

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr double kKappa = 0.5522847498307936;  // cubic quarter-circle handle

double len(Pt p) { return std::sqrt(dot(p, p)); }

double signedArea(const std::vector<Pt>& r) {
  double a = 0;
  for (size_t i = 0, n = r.size(); i < n; ++i) a += cross(r[i], r[(i + 1) % n]);
  return a / 2;
}

}  // namespace

bool invert(const Affine& m, Affine& out) {
  const double det = m[0] * m[3] - m[1] * m[2];
  if (!std::isfinite(det) || std::abs(det) < 1e-12) return false;
  const double id = 1 / det;
  out = {m[3] * id, -m[1] * id, -m[2] * id, m[0] * id, (m[2] * m[5] - m[3] * m[4]) * id,
         (m[1] * m[4] - m[0] * m[5]) * id};
  return true;
}

double maxScale(const Affine& m) {
  const double s = m[0] * m[0] + m[1] * m[1] + m[2] * m[2] + m[3] * m[3];
  const double det = m[0] * m[3] - m[1] * m[2];
  const double d = std::max(0.0, s * s - 4 * det * det);
  return std::sqrt((s + std::sqrt(d)) / 2);
}

// ------------------------------------------------------------ PathBuilder

void PathBuilder::flush(bool closed) {
  if (cur_.pts.size() >= 2 || (cur_.pts.size() == 1 && !closed)) {
    cur_.closed = closed;
    out_.push_back(std::move(cur_));
  }
  cur_ = {};
}

void PathBuilder::moveTo(Pt p) {
  flush(false);
  cur_.pts.push_back(p);
  last_ = p;
}

void PathBuilder::lineTo(Pt p) {
  if (cur_.pts.empty()) cur_.pts.push_back(last_);
  cur_.pts.push_back(p);
  last_ = p;
}

void PathBuilder::quadTo(Pt c, Pt p) {
  const Pt p0 = last_;
  const double m = len(p0 - c * 2 + p);
  const int n = std::clamp(int(std::ceil(std::sqrt(m / (4 * tol_)))), 1, 256);
  for (int i = 1; i <= n; ++i) {
    const double t = double(i) / n, u = 1 - t;
    lineTo(p0 * (u * u) + c * (2 * u * t) + p * (t * t));
  }
}

void PathBuilder::cubicTo(Pt c1, Pt c2, Pt p) {
  const Pt p0 = last_;
  const double m = std::max(len(p0 - c1 * 2 + c2), len(c1 - c2 * 2 + p));
  const int n = std::clamp(int(std::ceil(std::sqrt(0.75 * m / tol_))), 1, 512);
  for (int i = 1; i <= n; ++i) {
    const double t = double(i) / n, u = 1 - t;
    lineTo(p0 * (u * u * u) + c1 * (3 * u * u * t) + c2 * (3 * u * t * t) + p * (t * t * t));
  }
}

void PathBuilder::close() { flush(true); }

Path PathBuilder::take() {
  flush(false);
  return std::move(out_);
}

// ----------------------------------------------------------------- shapes

void addVertices(PathBuilder& b, const std::vector<Vertex>& v, bool closed) {
  if (v.empty()) return;
  b.moveTo(v[0].p);
  const size_t n = v.size();
  const size_t segs = closed ? n : n - 1;
  for (size_t i = 0; i < segs; ++i) {
    const Vertex& a = v[i];
    const Vertex& c = v[(i + 1) % n];
    const bool straight = a.out.x == a.p.x && a.out.y == a.p.y && c.in.x == c.p.x && c.in.y == c.p.y;
    if (straight) {
      b.lineTo(c.p);
    } else {
      b.cubicTo(a.out, c.in, c.p);
    }
  }
  if (closed) b.close();
}

void addRect(PathBuilder& b, double x0, double y0, double x1, double y1, double radius) {
  const double r = std::clamp(radius, 0.0, std::min(x1 - x0, y1 - y0) / 2);
  if (r <= 0) {
    b.moveTo({x0, y0});
    b.lineTo({x1, y0});
    b.lineTo({x1, y1});
    b.lineTo({x0, y1});
    b.close();
    return;
  }
  const double k = r * (1 - kKappa);
  b.moveTo({x0 + r, y0});
  b.lineTo({x1 - r, y0});
  b.cubicTo({x1 - k, y0}, {x1, y0 + k}, {x1, y0 + r});
  b.lineTo({x1, y1 - r});
  b.cubicTo({x1, y1 - k}, {x1 - k, y1}, {x1 - r, y1});
  b.lineTo({x0 + r, y1});
  b.cubicTo({x0 + k, y1}, {x0, y1 - k}, {x0, y1 - r});
  b.lineTo({x0, y0 + r});
  b.cubicTo({x0, y0 + k}, {x0 + k, y0}, {x0 + r, y0});
  b.close();
}

void addEllipse(PathBuilder& b, double cx, double cy, double rx, double ry) {
  const double kx = rx * kKappa, ky = ry * kKappa;
  b.moveTo({cx + rx, cy});
  b.cubicTo({cx + rx, cy + ky}, {cx + kx, cy + ry}, {cx, cy + ry});
  b.cubicTo({cx - kx, cy + ry}, {cx - rx, cy + ky}, {cx - rx, cy});
  b.cubicTo({cx - rx, cy - ky}, {cx - kx, cy - ry}, {cx, cy - ry});
  b.cubicTo({cx + kx, cy - ry}, {cx + rx, cy - ky}, {cx + rx, cy});
  b.close();
}

namespace {

// Polystar as in Lottie: first point straight up, clockwise on screen;
// roundness (0..1) turns vertices into curves with tangents along the circle.
void addPolystar(PathBuilder& b, int points, const double* radii, int count, double roundness) {
  std::vector<Vertex> v;
  const int n = points * count;
  v.reserve(size_t(n));
  for (int i = 0; i < n; ++i) {
    const double r = radii[i % count];
    const double a = -kPi / 2 + 2 * kPi * i / n;
    const Pt p{r * std::cos(a), r * std::sin(a)};
    const Pt t{-std::sin(a), std::cos(a)};  // direction of travel
    const double h = roundness * 2 * kPi * r / (points * 4.0);
    v.push_back({p, p - t * h, p + t * h});
  }
  addVertices(b, v, true);
}

}  // namespace

void addPolygon(PathBuilder& b, int points, double radius, double roundness) {
  if (points < 3 || !(radius > 0)) return;
  addPolystar(b, points, &radius, 1, roundness);
}

void addStar(PathBuilder& b, int points, double outer, double inner, double roundness) {
  if (points < 3 || !(outer > 0) || inner < 0) return;
  const double r[2] = {outer, inner};
  addPolystar(b, points, r, 2, roundness);
}

// ----------------------------------------------------------------- stroke

namespace {

void emit(Path& out, std::vector<Pt> ring) {
  if (ring.size() < 3) return;
  const double a = signedArea(ring);
  if (std::abs(a) < 1e-12) return;
  if (a < 0) std::reverse(ring.begin(), ring.end());
  out.push_back({std::move(ring), true});
}

void circle(Path& out, Pt c, double r, double tol) {
  const double step = 2 * std::acos(std::clamp(1 - tol / r, -1.0, 1.0));
  const int n = std::clamp(int(std::ceil(2 * kPi / std::max(step, 1e-3))), 8, 256);
  std::vector<Pt> ring;
  ring.reserve(size_t(n));
  for (int i = 0; i < n; ++i) {
    const double a = 2 * kPi * i / n;
    ring.push_back({c.x + r * std::cos(a), c.y + r * std::sin(a)});
  }
  emit(out, std::move(ring));
}

Pt normalOf(Pt d) { return {-d.y, d.x}; }

void cap(Path& out, Pt p, Pt d, double hw, Cap c, double tol) {
  // d points away from the line (outwards).
  const Pt n = normalOf(d) * hw;
  if (c == Cap::Round) {
    circle(out, p, hw, tol);
  } else if (c == Cap::Square) {
    emit(out, {p + n, p + n + d * hw, p - n + d * hw, p - n});
  }
}

void join(Path& out, Pt p, Pt d0, Pt d1, double hw, const StrokeStyle& s, double tol) {
  const double cr = cross(d0, d1), dt = dot(d0, d1);
  if (std::abs(cr) < 1e-9 && dt > 0) return;  // collinear
  if (s.join == Join::Round) {
    circle(out, p, hw, tol);
    return;
  }
  const double side = cr > 0 ? -1 : 1;  // outer side of the turn
  const Pt n0 = normalOf(d0) * side, n1 = normalOf(d1) * side;
  const Pt a = p + n0 * hw, b = p + n1 * hw;
  if (s.join == Join::Miter && dt > -0.9999) {
    const double c = 1 + dot(n0, n1);  // 2·cos²(θ/2)
    const double ratio = std::sqrt(2 / c);
    if (ratio <= s.miterLimit) {
      emit(out, {p, a, p + (n0 + n1) * (hw / c), b});
      return;
    }
  }
  emit(out, {p, a, b});
}

void strokePolyline(Path& out, const Polyline& in, const StrokeStyle& s, double hw, double tol) {
  std::vector<Pt> pts;
  pts.reserve(in.pts.size());
  for (const Pt& p : in.pts) {
    if (pts.empty() || len(p - pts.back()) > 1e-9) pts.push_back(p);
  }
  bool closed = in.closed;
  if (closed && pts.size() > 1 && len(pts.front() - pts.back()) <= 1e-9) pts.pop_back();
  const size_t n = pts.size();
  if (n == 0) return;
  if (n == 1) {
    if (s.cap == Cap::Round) circle(out, pts[0], hw, tol);
    if (s.cap == Cap::Square) {
      const Pt p = pts[0];
      emit(out, {{p.x - hw, p.y - hw}, {p.x + hw, p.y - hw}, {p.x + hw, p.y + hw}, {p.x - hw, p.y + hw}});
    }
    return;
  }
  if (n == 2) closed = false;
  const size_t segs = closed ? n : n - 1;
  std::vector<Pt> dirs(segs);
  for (size_t i = 0; i < segs; ++i) {
    const Pt a = pts[i], b = pts[(i + 1) % n];
    const Pt d = (b - a) * (1 / len(b - a));
    dirs[i] = d;
    const Pt nn = normalOf(d) * hw;
    emit(out, {a + nn, b + nn, b - nn, a - nn});
  }
  if (closed) {
    for (size_t i = 0; i < n; ++i) join(out, pts[i], dirs[(i + segs - 1) % segs], dirs[i], hw, s, tol);
  } else {
    for (size_t i = 1; i + 1 < n; ++i) join(out, pts[i], dirs[i - 1], dirs[i], hw, s, tol);
    cap(out, pts[0], dirs[0] * -1, hw, s.cap, tol);
    cap(out, pts[n - 1], dirs[segs - 1], hw, s.cap, tol);
  }
}

Path dashed(const Path& in, std::vector<double> d) {
  double sum = 0;
  for (double& x : d) {
    if (!std::isfinite(x) || x < 0) return in;
    sum += x;
  }
  if (d.empty() || sum <= 1e-9) return in;
  if (d.size() % 2) {
    const size_t k = d.size();
    for (size_t i = 0; i < k; ++i) d.push_back(d[i]);
    sum *= 2;
  }
  double total = 0;
  for (const Polyline& pl : in) {
    for (size_t i = 1; i < pl.pts.size(); ++i) total += len(pl.pts[i] - pl.pts[i - 1]);
    if (pl.closed && pl.pts.size() > 1) total += len(pl.pts.front() - pl.pts.back());
  }
  if (total / sum > 20000) return in;  // dashes far too small to see

  Path out;
  for (const Polyline& pl : in) {
    std::vector<Pt> pts = pl.pts;
    if (pl.closed && !pts.empty()) pts.push_back(pts.front());
    if (pts.empty()) continue;
    size_t idx = 0;
    double remaining = d[0];
    bool on = true;
    Polyline cur;
    cur.pts.push_back(pts[0]);
    for (size_t i = 1; i < pts.size(); ++i) {
      const Pt a = pts[i - 1], b = pts[i];
      const double L = len(b - a);
      double pos = 0;
      while (L - pos > remaining) {
        pos += remaining;
        const Pt q = a + (b - a) * (pos / L);
        if (on) {
          cur.pts.push_back(q);
          out.push_back(std::move(cur));
          cur = {};
        } else {
          cur.pts = {q};
        }
        on = !on;
        idx = (idx + 1) % d.size();
        remaining = d[idx];
      }
      remaining -= L - pos;
      if (on) cur.pts.push_back(b);
    }
    if (on && !cur.pts.empty()) out.push_back(std::move(cur));
  }
  return out;
}

}  // namespace

Path strokePath(const Path& in, const StrokeStyle& s, double tol) {
  Path out;
  const double hw = s.width / 2;
  if (!(hw > 0) || !std::isfinite(hw)) return out;
  const Path src = s.dash.empty() ? in : dashed(in, s.dash);
  for (const Polyline& pl : src) strokePolyline(out, pl, s, hw, tol);
  return out;
}

}  // namespace evo::render::detail
