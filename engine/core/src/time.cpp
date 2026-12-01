#include "evo/time.h"

#include <cstdio>

namespace evo {

namespace {
int64_t floorDiv(int64_t a, int64_t b) {
  const int64_t q = a / b;
  return (a % b != 0 && ((a < 0) != (b < 0))) ? q - 1 : q;
}
}  // namespace

Ticks snapToFrame(Ticks t, Rational fps) {
  const Ticks f = frameTicks(fps);
  const Ticks half = f / 2;
  return (t >= 0 ? (t + half) / f : -((-t + half) / f)) * f;
}

int64_t frameIndex(Ticks t, Rational fps) { return floorDiv(t, frameTicks(fps)); }

std::string timecode(Ticks t, Rational fps) {
  const bool negative = t < 0;
  const int64_t frames = frameIndex(negative ? -t : t, fps);
  // Nominal (rounded) frames per second for the FF field: 29.97 -> 30.
  const int64_t nominal = (fps.num + fps.den / 2) / fps.den;
  const int64_t ff = frames % nominal;
  const int64_t totalSeconds = frames / nominal;
  char buf[32];
  std::snprintf(buf, sizeof buf, "%s%02lld:%02lld:%02lld:%02lld", negative ? "-" : "",
                static_cast<long long>(totalSeconds / 3600), static_cast<long long>((totalSeconds / 60) % 60),
                static_cast<long long>(totalSeconds % 60), static_cast<long long>(ff));
  return buf;
}

}  // namespace evo
