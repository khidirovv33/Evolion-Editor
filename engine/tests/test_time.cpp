#include "check.h"
#include "evo/time.h"

using namespace evo;

TEST("time: frame durations are exact for common rates (ADR-0002)") {
  CHECK(frameTicks({24, 1}) == 29'400'000);
  CHECK(frameTicks({30, 1}) == 23'520'000);
  CHECK(frameTicks({30000, 1001}) == 23'543'520);
  CHECK(frameTicks({60000, 1001}) == 11'771'760);
  CHECK(frameTicks({120, 1}) * 120 == kTicksPerSecond);
}

TEST("time: snapping and frame index") {
  const Rational fps{30, 1};
  const Ticks f = frameTicks(fps);
  CHECK(snapToFrame(f * 10 + f / 2 - 1, fps) == f * 10);
  CHECK(snapToFrame(f * 10 + f / 2, fps) == f * 11);
  CHECK(snapToFrame(-(f / 2), fps) == -f);
  CHECK(frameIndex(f * 10 - 1, fps) == 9);
  CHECK(frameIndex(-1, fps) == -1);
}

TEST("time: timecode HH:MM:SS:FF, including 29.97 fps") {
  CHECK(timecode(0, {30, 1}) == "00:00:00:00");
  CHECK(timecode(12 * kTicksPerSecond + 18 * frameTicks({30, 1}), {30, 1}) == "00:00:12:18");
  CHECK(timecode(3661 * kTicksPerSecond, {25, 1}) == "01:01:01:00");
  CHECK(timecode(30 * frameTicks({30000, 1001}), {30000, 1001}) == "00:00:01:00");
  CHECK(timecode(-kTicksPerSecond, {30, 1}) == "-00:00:01:00");
}
