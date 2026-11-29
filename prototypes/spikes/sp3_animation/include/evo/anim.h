// SP-3: animation evaluation core (PROJECT_MODEL.md §5, ADR-0002).
#pragma once

#include <array>
#include <cmath>
#include <cstdint>
#include <vector>

namespace evo {

/// Time in ticks: 1 tick = 1/705 600 000 s (ADR-0002).
using Ticks = int64_t;
inline constexpr Ticks kTicksPerSecond = 705'600'000;

enum class Interp : uint8_t { Hold, Linear, Bezier };

/// Cubic Bezier easing through (0,0), (x1,y1), (x2,y2), (1,1); x1, x2 in [0, 1].
/// Polynomial coefficients are precomputed once so per-frame evaluation is a
/// few Horner steps (the Bezier solve dominated SP-3's first measurement).
struct Ease {
  Ease() : Ease(0, 0, 1, 1) {}
  Ease(double x1, double y1, double x2, double y2)
      : cx(3 * x1), bx(3 * (x2 - x1) - 3 * x1), ax(1 - 3 * x1 - (3 * (x2 - x1) - 3 * x1)),
        cy(3 * y1), by(3 * (y2 - y1) - 3 * y1), ay(1 - 3 * y1 - (3 * (y2 - y1) - 3 * y1)) {}

  /// Maps linear progress p in [0, 1] to eased progress (y may overshoot).
  double operator()(double p) const {
    double s = p;
    return solve(p, s);
  }

  /// Same, with a warm start: `s` is the curve parameter to start Newton from
  /// (e.g. last frame's solution) and receives the new one.
  double solve(double p, double& s) const;

 private:
  double x(double s) const { return ((ax * s + bx) * s + cx) * s; }
  double y(double s) const { return ((ay * s + by) * s + cy) * s; }
  double dx(double s) const { return (3 * ax * s + 2 * bx) * s + cx; }

  double cx, bx, ax, cy, by, ay;
};

inline double srgbToLinear(double c) {
  return c <= 0.04045 ? c / 12.92 : std::pow((c + 0.055) / 1.055, 2.4);
}
inline double linearToSrgb(double c) {
  return c <= 0.0031308 ? c * 12.92 : 1.055 * std::pow(c, 1.0 / 2.4) - 0.055;
}

/// Animatable property with N components. Either static (`value`) or keyed.
/// Storage is struct-of-arrays so evaluation touches little memory.
template <int N>
struct Track {
  using Value = std::array<double, N>;

  Value value{};               // static value (used when there are no keys)
  std::vector<Ticks> t;        // key times, strictly increasing (layer-local)
  std::vector<Value> v;        // key values
  std::vector<Interp> interp;  // interpolation of the segment leaving key i
  std::vector<Ease> ease;      // easing of the segment leaving key i
  bool isColor = false;        // interpolate RGB in linear light
  std::vector<Value> vLinear;  // key values converted to linear light (colours)

  /// Segment hint and Bezier warm start for sequential playback. They make
  /// eval() non-reentrant for one track; the engine keeps one evaluator per
  /// thread. They never change results, only the work needed to get them.
  mutable uint32_t hint = 0;
  mutable uint32_t warmSegment = UINT32_MAX;
  mutable double warmS = 0, warmP = -1;

  bool animated() const { return !t.empty(); }

  void addKey(Ticks time, const Value& val, Interp in = Interp::Linear, Ease e = {}) {
    t.push_back(time);
    v.push_back(val);
    interp.push_back(in);
    ease.push_back(e);
  }

  /// Must be called after keys are added (precomputes linear-light colours).
  void finalize() {
    if (!isColor) return;
    vLinear = v;
    for (auto& x : vLinear)
      for (int c = 0; c < N && c < 3; ++c) x[c] = srgbToLinear(x[c]);
  }

  /// Value at layer-local time `time`. No allocations.
  Value eval(Ticks time) const {
    const size_t n = t.size();
    if (n == 0) return value;
    if (time <= t[0]) return v[0];
    if (time >= t[n - 1]) return v[n - 1];
    const size_t i = segment(time);
    if (interp[i] == Interp::Hold) return v[i];
    const double p = double(time - t[i]) / double(t[i + 1] - t[i]);
    double e = p;
    if (interp[i] == Interp::Bezier) {
      // Warm start only helps for small steps (playback); after a jump
      // (scrubbing) the plain guess s = p is better.
      if (warmSegment != i || std::abs(p - warmP) > 0.05) {
        warmSegment = uint32_t(i);
        warmS = p;
      }
      warmP = p;
      e = ease[i].solve(p, warmS);
    }
    Value out;
    if (isColor) {
      for (int c = 0; c < N; ++c) {
        if (c < 3) {
          out[c] = linearToSrgb(vLinear[i][c] + (vLinear[i + 1][c] - vLinear[i][c]) * e);
        } else {
          out[c] = v[i][c] + (v[i + 1][c] - v[i][c]) * e;
        }
      }
    } else {
      for (int c = 0; c < N; ++c) out[c] = v[i][c] + (v[i + 1][c] - v[i][c]) * e;
    }
    return out;
  }

 private:
  /// Index i with t[i] <= time < t[i+1]; requires t[0] < time < t[n-1].
  size_t segment(Ticks time) const {
    size_t i = hint;
    const size_t last = t.size() - 1;
    if (i < last && t[i] <= time && time < t[i + 1]) return i;
    if (i + 1 < last && t[i + 1] <= time && time < t[i + 2]) return hint = uint32_t(i + 1);
    // Binary search: first key with t > time, minus one.
    size_t lo = 0, hi = last;
    while (hi - lo > 1) {
      const size_t mid = (lo + hi) / 2;
      if (t[mid] <= time) lo = mid; else hi = mid;
    }
    hint = uint32_t(lo);
    return lo;
  }
};

using Scalar = Track<1>;
using Vec2 = Track<2>;
using Color = Track<4>;

}  // namespace evo
