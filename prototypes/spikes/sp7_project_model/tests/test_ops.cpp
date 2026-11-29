// SP-7 unit tests: operation semantics, inverses, transactions, persistence.
#include <cstdio>
#include <filesystem>
#include <fstream>
#include <string>

#include "evo/store.h"
#include "gen.h"

namespace fs = std::filesystem;
using evo::json;

static int gFailed = 0, gPassed = 0;
#define CHECK(cond)                                                          \
  do {                                                                       \
    if (cond) {                                                              \
      ++gPassed;                                                             \
    } else {                                                                 \
      ++gFailed;                                                             \
      std::printf("FAIL %s:%d  %s\n", __FILE__, __LINE__, #cond);            \
    }                                                                        \
  } while (0)

template <typename F>
bool throws(F f) {
  try {
    f();
  } catch (const std::exception&) {
    return true;
  }
  return false;
}

static const std::string L0 = gen::ulid(100, 'M');

void testInverseRoundTrip() {
  // 2000 random transactions: apply -> inverse restores exactly -> redo.
  json p = gen::project(6, 60, 10);
  for (int seq = 1; seq <= 2000; ++seq) {
    const json before = p;
    const json tx = gen::tx(7, seq, p);
    const json inv = evo::applyTx(p, tx);
    const json after = p;
    evo::applyTx(p, inv);
    if (p != before) {
      CHECK(!"inverse did not restore the project");
      return;
    }
    evo::applyTx(p, tx);
    if (p != after) {
      CHECK(!"redo did not reproduce the project");
      return;
    }
  }
  CHECK(true);
}

void testTransactionRollback() {
  json p = gen::project(3, 9, 10);
  const json before = p;
  const json bad = {{"label", "bad"},
                    {"ops",
                     {{{"op", "layer.move"}, {"layerId", L0}, {"offset", 123}},
                      {{"op", "layer.trim"}, {"layerId", L0}, {"in", 10}, {"out", 5}}}}};
  CHECK(throws([&] { evo::applyTx(p, bad); }));
  CHECK(p == before);
}

void testKeySemantics() {
  json p = gen::project(1, 0, 10);
  auto prop = [&] { return p["compositions"][0]["layers"][0]["transform"]["opacity"]; };
  // Static -> animated.
  evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(1, 'K')}, {"t", 0}, {"v", 0.0}});
  evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(2, 'K')}, {"t", 100}, {"v", 1.0}});
  CHECK(prop()["keys"].size() == 2);
  // Update at an existing time keeps the key id.
  evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(3, 'K')}, {"t", 100}, {"v", 0.5}});
  CHECK(prop()["keys"].size() == 2);
  CHECK(prop()["keys"][1]["id"] == gen::ulid(2, 'K'));
  CHECK(prop()["keys"][1]["v"] == 0.5);
  // Keys stay sorted.
  evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(4, 'K')}, {"t", 50}, {"v", 0.2}});
  CHECK(prop()["keys"][1]["t"] == 50);
  // Removing down to the last key makes the property static with that value.
  evo::applyOp(p, {{"op", "key.remove"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"t", 0}});
  evo::applyOp(p, {{"op", "key.remove"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"t", 50}});
  evo::applyOp(p, {{"op", "key.remove"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"t", 100}});
  CHECK(prop() == json({{"value", 0.5}}));
  // Type and easing validation.
  CHECK(throws([&] { evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(5, 'K')}, {"t", 0}, {"v", {1, 2}}}); }));
  CHECK(throws([&] { evo::applyOp(p, {{"op", "key.set"}, {"layerId", L0}, {"prop", "transform.opacity"}, {"keyId", gen::ulid(6, 'K')}, {"t", 0}, {"v", 1}, {"interp", "bezier"}, {"ease", {1.5, 0, 0.5, 1}}}); }));
  CHECK(throws([&] { evo::applyOp(p, {{"op", "layer.move"}, {"layerId", "01JZZZZZZZZZZZZZZZZZZZZZZZ"}, {"offset", 0}}); }));
}

void testParentGuard() {
  json p = gen::project(2, 0, 10);
  p["compositions"][0]["layers"][1]["parentId"] = L0;
  CHECK(throws([&] { evo::applyOp(p, {{"op", "layer.remove"}, {"layerId", L0}}); }));
}

void testStore(const fs::path& root) {
  const fs::path dir = root / "store";
  fs::remove_all(dir);
  json base = gen::project(4, 40, 10);
  {
    auto s = evo::ProjectStore::create(dir, base);
    for (int seq = 1; seq <= 10; ++seq) s.apply(gen::tx(3, seq, s.project()));
    CHECK(s.revision() == 10);
  }
  json expected = base;
  for (int seq = 1; seq <= 10; ++seq) evo::applyTx(expected, gen::tx(3, seq, expected));

  evo::RecoveryReport rep;
  {
    auto s = evo::ProjectStore::open(dir, &rep);
    CHECK(rep.replayed == 10);
    CHECK(s.revision() == 10);
    json got = s.project();
    got["meta"].erase("revision");
    json want = expected;
    want["meta"].erase("revision");
    CHECK(got == want);
    for (int seq = 11; seq <= 15; ++seq) s.apply(gen::tx(3, seq, s.project()));
  }
  // Torn last line: earlier entries are kept, the tail is dropped.
  {
    std::ofstream j(dir / "journal.log", std::ios::app | std::ios::binary);
    j << R"({"seq":16,"tx":{"label":"torn","ops":[{"op":"layer.mo)";
  }
  {
    auto s = evo::ProjectStore::open(dir, &rep);
    CHECK(rep.snapshotRevision == 10);
    CHECK(rep.replayed == 5);
    CHECK(rep.droppedTail);
    CHECK(s.revision() == 15);
  }
  // Corrupt snapshot: falls back to the newest backup.
  {
    std::ofstream f(dir / "project.json", std::ios::binary | std::ios::trunc);
    f << "{ not json";
  }
  {
    auto s = evo::ProjectStore::open(dir, &rep);
    CHECK(rep.usedBackup);
    CHECK(s.revision() >= 10);
  }
}

int main(int argc, char** argv) {
  const fs::path root = argc > 1 ? fs::path(argv[1]) : fs::temp_directory_path() / "evolion_sp7";
  fs::create_directories(root);
  testInverseRoundTrip();
  testTransactionRollback();
  testKeySemantics();
  testParentGuard();
  testStore(root);
  std::printf("%d passed, %d failed\n", gPassed, gFailed);
  return gFailed == 0 ? 0 : 1;
}
