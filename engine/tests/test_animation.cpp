// Engine animation vs the shared reference vectors (shared/project-format/vectors),
// plus the zero-allocation guarantee for evaluate() (spike SP-3).
#include <atomic>
#include <cmath>
#include <cstdlib>
#include <new>
#include <string>
#include <unordered_map>

#include "check.h"
#include "evo/load.h"

static std::atomic<long> gAllocs{0};
void* operator new(std::size_t n) {
  gAllocs.fetch_add(1, std::memory_order_relaxed);
  if (void* p = std::malloc(n ? n : 1)) return p;
  throw std::bad_alloc();
}
void operator delete(void* p) noexcept { std::free(p); }
void operator delete(void* p, std::size_t) noexcept { std::free(p); }

namespace fs = std::filesystem;
using nlohmann::json;

namespace {

bool close(double got, double want) { return std::abs(got - want) <= 1e-6 * std::max(1.0, std::abs(want)); }

template <size_t N>
bool closeArr(const std::array<double, N>& got, const json& want) {
  for (size_t i = 0; i < N; ++i) {
    if (!close(got[i], want.at(i).get<double>())) return false;
  }
  return true;
}

}  // namespace

TEST("animation: matches reference vectors within 1e-6 and evaluates without allocations") {
  int files = 0;
  long checks = 0;
  for (const auto& entry : fs::directory_iterator(EVO_VECTORS_DIR)) {
    if (entry.path().extension() != ".json") continue;
    const json doc = evo::readJsonFile(entry.path().string());
    const auto layers = evo::loadMainComposition(doc.at("project"));
    evo::Evaluator ev(layers);
    std::unordered_map<std::string, int> index;
    for (int i = 0; i < int(ev.layers().size()); ++i) index[ev.layers()[i]->id] = i;

    for (const json& s : doc.at("samples")) {
      ev.evaluate(s.at("t").get<evo::Ticks>());
      for (const auto& [id, want] : s.at("layers").items()) {
        const auto it = index.find(id);
        CHECK(it != index.end());
        if (it == index.end()) continue;
        const evo::LayerResult& r = ev.results()[it->second];
        CHECK(r.active == want.at("active").get<bool>());
        CHECK(r.local == want.at("local").get<evo::Ticks>());
        CHECK(closeArr(r.position, want.at("position")));
        CHECK(closeArr(r.scale, want.at("scale")));
        CHECK(closeArr(r.anchor, want.at("anchor")));
        CHECK(close(r.rotation, want.at("rotation").get<double>()));
        CHECK(close(r.opacity, want.at("opacity").get<double>()));
        CHECK(closeArr(r.world, want.at("world")));
        if (want.contains("color")) CHECK(closeArr(r.color, want.at("color")));
        ++checks;
      }
    }
    const long before = gAllocs.load();
    for (auto it = doc.at("samples").rbegin(); it != doc.at("samples").rend(); ++it) {
      ev.evaluate((*it).at("t").get<evo::Ticks>());
    }
    CHECK(gAllocs.load() == before);
    ++files;
  }
  CHECK(files >= 9);
  CHECK(checks > 1000);
}
