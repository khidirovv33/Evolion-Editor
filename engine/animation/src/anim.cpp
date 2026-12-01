#include "evo/anim.h"

namespace evo {

double Ease::solve(double p, double& s) const {
  if (p <= 0) {
    s = 0;
    return 0;
  }
  if (p >= 1) {
    s = 1;
    return 1;
  }
  // x(s) is monotonic on [0, 1] (x1, x2 in [0, 1]), so every evaluation also
  // narrows a bracket [lo, hi] around the root.
  double lo = 0, hi = 1;
  if (!(s > 0 && s < 1)) s = p;

  // Phase 1: plain Newton from the (warm) guess — usually 1–3 steps.
  for (int i = 0; i < 8; ++i) {
    const double err = x(s) - p;
    if (err > -1e-12 && err < 1e-12) return y(s);
    if (err < 0) lo = s; else hi = s;
    const double d = dx(s);
    if (d > -1e-9 && d < 1e-9) break;
    const double next = s - err / d;
    if (!(next > 0 && next < 1)) break;
    s = next;
  }

  // Phase 2 (rare): safeguarded Newton inside the bracket.
  for (int i = 0; i < 64 && hi - lo > 1e-15; ++i) {
    if (!(s > lo && s < hi)) s = (lo + hi) / 2;
    const double err = x(s) - p;
    if (err > -1e-12 && err < 1e-12) break;
    if (err < 0) lo = s; else hi = s;
    const double d = dx(s);
    const double next = (d > 1e-9 || d < -1e-9) ? s - err / d : lo;
    s = (next > lo && next < hi) ? next : (lo + hi) / 2;
  }
  return y(s);
}

}  // namespace evo
