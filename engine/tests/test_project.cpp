// Operations, inverses, transactions, persistence (from spike SP-7) and
// the Project layer: undo/redo and gestures.
#include <fstream>

#include "check.h"
#include "evo/project.h"
#include "gen.h"

namespace fs = std::filesystem;
using evo::json;

static const std::string L0 = gen::ulid(100, 'M');

TEST("ops: 2000 random transactions — inverse restores, redo reproduces") {
  json p = gen::project(6, 60, 10);
  for (int seq = 1; seq <= 2000; ++seq) {
    const json before = p;
    const json tx = gen::tx(7, seq, p);
    const json inv = evo::applyTx(p, tx);
    const json after = p;
    evo::applyTx(p, inv);
    CHECK(p == before);
    evo::applyTx(p, tx);
    CHECK(p == after);
    if (p != after) break;
  }
}

TEST("ops: failing transaction rolls back completely") {
  json p = gen::project(3, 9, 10);
  const json before = p;
  const json bad = {{"label", "bad"},
                    {"ops",
                     {{{"op", "layer.move"}, {"layerId", L0}, {"offset", 123}},
                      {{"op", "layer.trim"}, {"layerId", L0}, {"in", 10}, {"out", 5}}}}};
  CHECK_THROWS(evo::applyTx(p, bad));
  CHECK(p == before);
}

static fs::path freshDir(const char* name) {
  const fs::path d = check::workDir() / name;
  fs::remove_all(d);
  return d;
}

TEST("project: undo/redo are journaled and survive reopening") {
  const fs::path dir = freshDir("undo");
  json base = gen::project(3, 0, 10);
  {
    evo::Project p(evo::ProjectStore::create(dir, base));
    const json move = {{"label", "сдвиг"}, {"ops", {{{"op", "layer.move"}, {"layerId", L0}, {"offset", 1000}}}}};
    p.apply(move);
    CHECK(p.canUndo());
    CHECK(p.undo() == "сдвиг");
    CHECK(p.document()["compositions"][0]["layers"][0]["time"]["offset"] == 0);
    CHECK(p.canRedo());
    CHECK(p.redo() == "сдвиг");
    CHECK(p.revision() == 3);  // apply + undo + redo
  }
  evo::RecoveryReport rep;
  auto store = evo::ProjectStore::open(dir, &rep);
  CHECK(rep.replayed == 3);
  CHECK(store.project()["compositions"][0]["layers"][0]["time"]["offset"] == 1000);
}

TEST("project: a gesture is one undo step and one journal entry; rollback restores") {
  const fs::path dir = freshDir("gesture");
  json base = gen::project(2, 0, 10);
  evo::Project p(evo::ProjectStore::create(dir, base));
  const json start = p.document();

  p.beginGesture("перемещение");
  for (int i = 1; i <= 30; ++i) {
    p.gestureApply({{"op", "prop.set"}, {"layerId", L0}, {"prop", "transform.position"}, {"value", {540 + i, 960}}});
  }
  CHECK(p.revision() == 0);  // live ops are not journaled
  CHECK_THROWS(p.apply({{"label", "x"}, {"ops", json::array()}}));  // no tx during a gesture
  p.endGesture(true);
  CHECK(p.revision() == 1);
  CHECK(p.document()["compositions"][0]["layers"][0]["transform"]["position"]["value"][0] == 570);
  p.undo();
  CHECK(p.document() == start);

  p.beginGesture("отмена жеста");
  p.gestureApply({{"op", "layer.move"}, {"layerId", L0}, {"offset", 5}});
  p.endGesture(false);
  CHECK(p.document() == start);
  CHECK(!p.inGesture());
}

TEST("store: torn journal tail is dropped, earlier entries kept") {
  const fs::path dir = freshDir("torn");
  json base = gen::project(4, 40, 10);
  {
    auto s = evo::ProjectStore::create(dir, base);
    for (int seq = 1; seq <= 5; ++seq) s.apply(gen::tx(3, seq, s.project()));
  }
  {
    std::ofstream j(dir / "journal.log", std::ios::app | std::ios::binary);
    j << R"({"seq":6,"tx":{"label":"torn","ops":[{"op":"layer.mo)";
  }
  evo::RecoveryReport rep;
  auto s = evo::ProjectStore::open(dir, &rep);
  CHECK(rep.replayed == 5);
  CHECK(rep.droppedTail);
  CHECK(s.revision() == 5);
}
