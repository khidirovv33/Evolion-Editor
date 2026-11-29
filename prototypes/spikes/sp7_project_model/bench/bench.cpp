// SP-7 benchmark (TECH_SPIKES.md): project of 10 minutes / 30 layers / 5 000
// keyframes. Measures load, op apply, journal append (with/without fsync)
// and snapshot write.
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <filesystem>
#include <vector>

#include "evo/store.h"
#include "gen.h"

namespace fs = std::filesystem;
using evo::json;
using Clock = std::chrono::steady_clock;

namespace {

double ms(Clock::time_point a, Clock::time_point b) { return std::chrono::duration<double, std::milli>(b - a).count(); }

struct Stat {
  double mean, p50, p95, max;
};

Stat stat(std::vector<double> v) {
  std::sort(v.begin(), v.end());
  double s = 0;
  for (double x : v) s += x;
  return {s / double(v.size()), v[v.size() / 2], v[size_t(double(v.size() - 1) * 0.95)], v.back()};
}

void print(const char* name, const Stat& s) {
  std::printf("  %-34s mean %7.3f ms  p50 %7.3f  p95 %7.3f  max %7.3f\n", name, s.mean, s.p50, s.p95, s.max);
}

}  // namespace

int main(int argc, char** argv) {
  const fs::path root = argc > 1 ? fs::path(argv[1]) : fs::path("bench-work");
  fs::remove_all(root);
  fs::create_directories(root);

  const json big = gen::project(30, 5000, 600);
  const std::string text = big.dump();
  std::printf("SP-7 bench: 30 layers, 5 000 keyframes, 10 min; project.json %.0f KB\n", double(text.size()) / 1024);

  // Pre-generate transactions so generation cost is not measured.
  const int kTx = 1000;
  std::vector<json> txs;
  {
    json scratch = big;
    for (int seq = 1; seq <= kTx; ++seq) {
      txs.push_back(gen::tx(11, seq, scratch));
      evo::applyTx(scratch, txs.back());
    }
  }

  // 1. Load (parse + open, no journal).
  {
    auto s = evo::ProjectStore::create(root / "load", big);
  }
  std::vector<double> load;
  for (int i = 0; i < 20; ++i) {
    const auto a = Clock::now();
    auto s = evo::ProjectStore::open(root / "load");
    load.push_back(ms(a, Clock::now()));
  }
  print("load (open project)", stat(load));

  // 2. Apply in memory only.
  {
    json p = big;
    std::vector<double> t;
    for (const json& tx : txs) {
      const auto a = Clock::now();
      evo::applyTx(p, tx);
      t.push_back(ms(a, Clock::now()));
    }
    print("apply tx in memory", stat(t));
  }

  // 3/4. Apply + journal append, without and with fsync.
  for (const bool durable : {false, true}) {
    auto s = evo::ProjectStore::create(root / (durable ? "fsync" : "nofsync"), big);
    s.durable = durable;
    std::vector<double> t;
    for (const json& tx : txs) {
      const auto a = Clock::now();
      s.apply(tx);
      t.push_back(ms(a, Clock::now()));
    }
    print(durable ? "apply + journal + fsync" : "apply + journal (no fsync)", stat(t));

    // 5. Snapshot.
    if (durable) {
      std::vector<double> snap;
      for (int i = 0; i < 10; ++i) {
        const auto a = Clock::now();
        s.snapshot();
        snap.push_back(ms(a, Clock::now()));
      }
      print("snapshot (atomic write)", stat(snap));
      std::printf("\nsnapshot for validation: %s\n", (root / "fsync" / "project.json").string().c_str());
    }
  }
  return 0;
}
