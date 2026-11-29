// SP-3 benchmark: 10 000 animated properties per frame (TECH_SPIKES.md).
// 2 000 layers × 5 animated transform tracks (anchor, position, scale,
// rotation, opacity), 8 Bezier keys each over 10 s; plus parenting chains.
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <random>
#include <vector>

#include "evo/scene.h"

using namespace evo;
using Clock = std::chrono::steady_clock;

namespace {

std::vector<Layer> makeScene(int layerCount, int keysPerTrack, Interp interp = Interp::Bezier) {
  std::mt19937 rng(42);
  std::uniform_real_distribution<double> u(0, 1);
  const Ticks span = 10 * kTicksPerSecond;

  auto keys = [&](auto& track, auto makeValue) {
    for (int k = 0; k < keysPerTrack; ++k) {
      const Ticks t = span * k / (keysPerTrack - 1);
      track.addKey(t, makeValue(), interp, Ease{u(rng), u(rng) * 1.4 - 0.2, u(rng), u(rng) * 1.4 - 0.2});
    }
    track.finalize();
  };

  std::vector<Layer> layers(layerCount);
  for (int i = 0; i < layerCount; ++i) {
    Layer& l = layers[i];
    l.id = "L" + std::to_string(i);
    l.in = 0;
    l.out = span;
    keys(l.transform.anchor, [&] { return std::array<double, 2>{u(rng) * 50, u(rng) * 50}; });
    keys(l.transform.position, [&] { return std::array<double, 2>{u(rng) * 1080, u(rng) * 1920}; });
    keys(l.transform.scale, [&] { return std::array<double, 2>{u(rng) * 2, u(rng) * 2}; });
    keys(l.transform.rotation, [&] { return std::array<double, 1>{u(rng) * 720 - 360}; });
    keys(l.transform.opacity, [&] { return std::array<double, 1>{u(rng)}; });
    // Every 4th layer is parented to the previous one (short chains).
    if (i % 4 != 0) l.parentId = layers[i - 1].id;
  }
  return layers;
}

struct Result {
  double meanMs, p99Ms, maxMs;
};

template <typename TimeFn>
Result run(Evaluator& ev, int frames, TimeFn timeOf) {
  std::vector<double> ms;
  ms.reserve(frames);
  for (int f = 0; f < frames; ++f) {
    const Ticks T = timeOf(f);
    const auto a = Clock::now();
    ev.evaluate(T);
    const auto b = Clock::now();
    ms.push_back(std::chrono::duration<double, std::milli>(b - a).count());
  }
  std::sort(ms.begin(), ms.end());
  double sum = 0;
  for (double v : ms) sum += v;
  return {sum / frames, ms[size_t(frames * 0.99)], ms.back()};
}

}  // namespace

int main() {
  const int layers = 2000;
  const auto scene = makeScene(layers, 8);
  Evaluator ev(scene);
  const int props = layers * 5;

  // Warm-up.
  for (int f = 0; f < 60; ++f) ev.evaluate(f * kTicksPerSecond / 30);

  const Ticks frame30 = kTicksPerSecond / 30;
  const auto play = run(ev, 3000, [&](int f) { return (f % 300) * frame30; });

  std::mt19937 rng(7);
  std::uniform_int_distribution<Ticks> any(0, 10 * kTicksPerSecond);
  std::vector<Ticks> scrub(3000);
  for (auto& t : scrub) t = any(rng);
  const auto jump = run(ev, 3000, [&](int f) { return scrub[f]; });

  // Same scene with linear keys: isolates the cost of Bezier easing.
  const auto linearScene = makeScene(layers, 8, Interp::Linear);
  Evaluator evLinear(linearScene);
  for (int f = 0; f < 60; ++f) evLinear.evaluate(f * frame30);
  const auto lin = run(evLinear, 3000, [&](int f) { return (f % 300) * frame30; });

  volatile double sink = 0;
  for (const auto& r : ev.results()) sink = sink + r.world[4];

  std::printf("SP-3 bench: %d layers, %d animated properties (8 Bezier keys each)\n", layers, props);
  std::printf("  playback (sequential 30 fps): mean %.3f ms, p99 %.3f ms, max %.3f ms\n", play.meanMs,
              play.p99Ms, play.maxMs);
  std::printf("  scrubbing (random times):     mean %.3f ms, p99 %.3f ms, max %.3f ms\n", jump.meanMs,
              jump.p99Ms, jump.maxMs);
  std::printf("  playback, linear keys only:   mean %.3f ms, p99 %.3f ms, max %.3f ms\n", lin.meanMs,
              lin.p99Ms, lin.maxMs);
  std::printf("  threshold: <= 1.000 ms per frame on the reference phone -> %s on this machine\n",
              play.p99Ms <= 1.0 ? "PASS" : "FAIL");
  return 0;
}
