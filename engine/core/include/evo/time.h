// Time in Evolion (ADR-0002): integer ticks, 1 tick = 1/705 600 000 s.
#pragma once

#include <cstdint>
#include <string>

namespace evo {

using Ticks = int64_t;
inline constexpr Ticks kTicksPerSecond = 705'600'000;

/// Frame rate as a rational number, e.g. {30000, 1001} for 29.97 fps.
struct Rational {
  int64_t num = 30;
  int64_t den = 1;
};

/// Duration of one frame in ticks. Exact for 23.976–120 fps (ADR-0002).
inline Ticks frameTicks(Rational fps) { return kTicksPerSecond * fps.den / fps.num; }

/// Nearest frame boundary (half frames round away from zero).
Ticks snapToFrame(Ticks t, Rational fps);

/// Frame index containing time t (floor).
int64_t frameIndex(Ticks t, Rational fps);

/// "HH:MM:SS:FF" for non-negative times; negative times get a leading '-'.
std::string timecode(Ticks t, Rational fps);

}  // namespace evo
