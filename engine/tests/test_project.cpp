// Operations, inverses, transactions, persistence (from spike SP-7) and
// the Project layer: undo/redo and gestures.
#include <fstream>
#include <map>

#include "check.h"
#include "evo/project.h"
#include "gen.h"

namespace fs = std::filesystem;
using evo::json;

static const std::string L0 = gen::ulid(100, 'M');

static void countOps(const json& op, std::map<std::string, int>& seen) {
  ++seen[op["op"].get<std::string>()];
  if (op["op"] == "ops.batch") {
    for (const json& o : op["ops"]) countOps(o, seen);
  }
}

TEST("ops: 2000 random transactions — inverse restores, redo reproduces") {
  json p = gen::project(6, 60, 10);
  std::map<std::string, int> seen;
  for (int seq = 1; seq <= 2000; ++seq) {
    const std::string before = p.dump();
    const json tx = gen::tx(7, seq, p);
    for (const json& op : tx["ops"]) countOps(op, seen);
    const json inv = evo::applyTx(p, tx);
    const std::string after = p.dump();
    evo::applyTx(p, inv);
    CHECK(p.dump() == before);
    evo::applyTx(p, tx);
    CHECK(p.dump() == after);
    if (p.dump() != after) break;
  }
  // The generator exercises every operation.
  for (const char* name : {"layer.add", "layer.remove", "layer.move", "layer.trim", "prop.set", "key.set", "key.remove",
                           "layer.split", "layer.duplicate", "layer.reorder", "layer.update", "ops.batch"}) {
    CHECK(seen[name] > 0);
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

// ---- Step-06 operations: layer.split / duplicate / reorder / update, ops.batch

static const std::string L1 = gen::ulid(101, 'M'), L2 = gen::ulid(102, 'M');
static const std::string G = gen::ulid(7, 'A'), GA = gen::ulid(7, 'B'), GB = gen::ulid(7, 'D');
constexpr int64_t S = gen::S;

/// Three keyed shape layers (L0 has an effect and a mask) and a group G
/// holding GA and GB (GB parented to GA).
static json richProject() {
  json p = gen::project(3, 9, 10);
  json& l0 = p["compositions"][0]["layers"][0];
  l0["effects"] = json::array();
  l0["effects"].push_back({{"id", gen::ulid(1, 'X')},
                           {"type", "evo.blur"},
                           {"typeVersion", 1},
                           {"enabled", true},
                           {"params",
                            {{"radius",
                              {{"keys",
                                {{{"id", gen::ulid(2, 'X')}, {"t", 0}, {"v", 1}},
                                 {{"id", gen::ulid(3, 'X')}, {"t", S}, {"v", 5}}}}}}}}});
  l0["masks"] = json::array();
  l0["masks"].push_back({{"id", gen::ulid(4, 'X')},
                         {"mode", "add"},
                         {"inverted", false},
                         {"geometry", {{"type", "rect"}, {"size", {{"value", {100, 100}}}}}}});
  p["compositions"][0]["layers"].push_back(gen::groupLayer(7, 0));
  return p;
}

static json& layersOf(json& p) { return p["compositions"][0]["layers"]; }

/// Applies `op`, checks that its inverse restores the document byte for byte
/// and that re-applying reproduces it; returns the inverse.
static json applyChecked(json& p, const json& op, bool& ok) {
  const std::string before = p.dump();
  const json inv = evo::applyOp(p, op);
  const std::string after = p.dump();
  json undone = p;
  evo::applyOp(undone, inv);
  json redone = undone;
  evo::applyOp(redone, op);
  ok = undone.dump() == before && redone.dump() == after;
  return inv;
}

/// True when `op` is refused with OpError and the document is unchanged.
static bool rejected(const json& p, const json& op) {
  json work = p;
  bool opError = false;
  try {
    evo::applyOp(work, op);
  } catch (const evo::OpError&) {
    opError = true;
  } catch (...) {
  }
  return opError && work.dump() == p.dump();
}

static std::vector<std::string> idsOf(const json& j) {
  std::vector<std::string> ids;
  gen::collectIds(j, ids);
  return ids;
}

TEST("ops: layer.split copies above with new ids; inverse restores") {
  json p = richProject();
  const json l0 = layersOf(p)[0];
  const json ids = gen::newIdsFor(l0, 1);
  CHECK(ids.size() == idsOf(l0).size());
  CHECK(ids.size() > 5);  // layer, keys, effect, effect keys, mask
  bool ok = false;
  const json inv = applyChecked(p, {{"op", "layer.split"}, {"layerId", L0}, {"at", 4 * S}, {"newIds", ids}}, ok);
  CHECK(ok);
  const json& copy = layersOf(p)[0];
  const json& orig = layersOf(p)[1];
  CHECK(layersOf(p).size() == 5);
  CHECK(copy["id"] == ids[L0]);
  CHECK(copy["time"]["in"] == 4 * S);
  CHECK(copy["time"]["out"] == 10 * S);
  CHECK(copy["time"]["offset"] == l0["time"]["offset"]);
  CHECK(orig["id"] == L0);
  CHECK(orig["time"]["in"] == 0);
  CHECK(orig["time"]["out"] == 4 * S);
  CHECK(copy["effects"][0]["id"] == ids[gen::ulid(1, 'X')]);
  CHECK(copy["masks"][0]["id"] == ids[gen::ulid(4, 'X')]);
  // Keyframes are copied whole, only their ids change.
  CHECK(copy["transform"]["position"]["keys"].size() == l0["transform"]["position"]["keys"].size());
  CHECK(copy["transform"]["position"]["keys"][0]["v"] == l0["transform"]["position"]["keys"][0]["v"]);
  for (const std::string& id : idsOf(copy)) CHECK(ids.contains(id) == false);  // no old id left
  const json expected = {{"op", "ops.batch"},
                         {"ops",
                          {{{"op", "layer.remove"}, {"layerId", ids[L0]}},
                           {{"op", "layer.trim"}, {"layerId", L0}, {"in", 0}, {"out", 10 * S}}}}};
  CHECK(inv == expected);
}

TEST("ops: layer.split of a group remaps nested ids and parentIds") {
  json p = richProject();
  json& ls = layersOf(p);
  ls[1]["parentId"] = L2;  // the copy of L1 keeps its sibling parent
  const json ids = gen::newIdsFor(ls[3], 2);
  bool ok = false;
  applyChecked(p, {{"op", "layer.split"}, {"layerId", G}, {"at", S}, {"newIds", ids}}, ok);
  CHECK(ok);
  const json& copy = layersOf(p)[3];
  CHECK(copy["id"] == ids[G]);
  CHECK(copy["layers"][0]["id"] == ids[GA]);
  CHECK(copy["layers"][1]["id"] == ids[GB]);
  CHECK(copy["layers"][1]["parentId"] == ids[GA]);
  CHECK(copy["layers"][1]["transform"]["rotation"]["keys"][1]["id"] == ids[gen::ulid(7, 'F')]);

  json q = richProject();
  layersOf(q)[1]["parentId"] = L2;
  applyChecked(q, {{"op", "layer.split"}, {"layerId", L1}, {"at", S}, {"newIds", gen::newIdsFor(layersOf(q)[1], 3)}}, ok);
  CHECK(ok);
  CHECK(layersOf(q)[1]["parentId"] == L2);
}

TEST("ops: layer.split rejections") {
  json p = richProject();
  const json ids = gen::newIdsFor(layersOf(p)[0], 1);
  auto split = [&](const json& at, const json& newIds) {
    return json{{"op", "layer.split"}, {"layerId", L0}, {"at", at}, {"newIds", newIds}};
  };
  CHECK(!rejected(p, split(S, ids)));
  CHECK(rejected(p, split(0, ids)));       // at == in
  CHECK(rejected(p, split(10 * S, ids)));  // at == out
  CHECK(rejected(p, split(11 * S, ids)));
  CHECK(rejected(p, split(-S, ids)));
  CHECK(rejected(p, split("1", ids)));
  CHECK(rejected(p, split(1.5, ids)));
  CHECK(rejected(p, {{"op", "layer.split"}, {"layerId", L0}, {"at", S}}));  // no newIds
  CHECK(rejected(p, split(S, json::array())));
  CHECK(rejected(p, {{"op", "layer.split"}, {"layerId", gen::ulid(999, 'M')}, {"at", S}, {"newIds", ids}}));

  json missing = ids;
  missing.erase(gen::ulid(3, 'X'));
  CHECK(rejected(p, split(S, missing)));
  json extra = ids;
  extra[gen::ulid(5, 'X')] = gen::ulid(5, 'Y');
  CHECK(rejected(p, split(S, extra)));
  for (const json& bad : {json("abc"), json("01jn0000000000000000000001"), json("81JN0000000000000000000001"),
                          json("01JN000000000000000000000I"), json(42), json(nullptr)}) {
    json invalid = ids;
    invalid[L0] = bad;
    CHECK(rejected(p, split(S, invalid)));
  }
  json dup = ids;
  dup[gen::ulid(1, 'X')] = ids[L0];
  CHECK(rejected(p, split(S, dup)));
  for (const std::string& used : {L1, L0, gen::ulid(2, 'X'), gen::ulid(1, 'C'), gen::ulid(1, 'P'), GB}) {
    json taken = ids;
    taken[gen::ulid(4, 'X')] = used;
    CHECK(rejected(p, split(S, taken)));
  }

  layersOf(p)[0]["locked"] = true;
  CHECK(rejected(p, split(S, ids)));
}

TEST("ops: locked layers refuse move/trim/split; update can unlock") {
  json p = richProject();
  layersOf(p)[0]["locked"] = true;
  CHECK(rejected(p, {{"op", "layer.move"}, {"layerId", L0}, {"offset", 5}}));
  CHECK(rejected(p, {{"op", "layer.trim"}, {"layerId", L0}, {"in", 1}}));
  CHECK(rejected(p, {{"op", "layer.split"}, {"layerId", L0}, {"at", S}, {"newIds", gen::newIdsFor(layersOf(p)[0], 1)}}));
  bool ok = false;
  applyChecked(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", {{"name", "Still editable"}}}}, ok);
  CHECK(ok);
  applyChecked(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", {{"locked", false}}}}, ok);
  CHECK(ok);
  CHECK(!rejected(p, {{"op", "layer.move"}, {"layerId", L0}, {"offset", 5}}));
}

TEST("ops: layer.duplicate inserts above by default or at index; keeps parentId") {
  json p = richProject();
  layersOf(p)[1]["parentId"] = L2;
  layersOf(p)[1]["locked"] = true;  // duplicating a locked layer is allowed
  const json ids = gen::newIdsFor(layersOf(p)[1], 1);
  bool ok = false;
  const json inv = applyChecked(p, {{"op", "layer.duplicate"}, {"layerId", L1}, {"newIds", ids}}, ok);
  CHECK(ok);
  CHECK(inv == json({{"op", "layer.remove"}, {"layerId", ids[L1]}}));
  CHECK(layersOf(p)[1]["id"] == ids[L1]);
  CHECK(layersOf(p)[2]["id"] == L1);
  CHECK(layersOf(p)[1]["parentId"] == L2);
  CHECK(layersOf(p)[1]["time"] == layersOf(p)[2]["time"]);

  json q = richProject();
  applyChecked(q, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", gen::newIdsFor(layersOf(q)[0], 2)}, {"index", 4}},
               ok);
  CHECK(ok);
  CHECK(layersOf(q)[4]["id"] == gen::newIdsFor(layersOf(q)[0], 2)[L0]);

  // Inside a group: the copy stays in the group.
  json g = richProject();
  const json gaIds = gen::newIdsFor(layersOf(g)[3]["layers"][1], 3);
  applyChecked(g, {{"op", "layer.duplicate"}, {"layerId", GB}, {"newIds", gaIds}, {"index", 0}}, ok);
  CHECK(ok);
  CHECK(layersOf(g)[3]["layers"].size() == 3);
  CHECK(layersOf(g)[3]["layers"][0]["parentId"] == GA);

  json r = richProject();
  const json rIds = gen::newIdsFor(layersOf(r)[0], 4);
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", rIds}, {"index", 5}}));
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", rIds}, {"index", -1}}));
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", rIds}, {"index", "0"}}));
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}}));
  json partial = rIds;
  partial.erase(L0);
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", partial}}));
  json taken = rIds;
  taken[L0] = L2;
  CHECK(rejected(r, {{"op", "layer.duplicate"}, {"layerId", L0}, {"newIds", taken}}));
}

TEST("ops: layer.reorder within its container, no clamping") {
  json p = richProject();
  bool ok = false;
  const json inv = applyChecked(p, {{"op", "layer.reorder"}, {"layerId", L0}, {"index", 2}}, ok);
  CHECK(ok);
  CHECK(inv == json({{"op", "layer.reorder"}, {"layerId", L0}, {"index", 0}}));
  CHECK(layersOf(p)[0]["id"] == L1);
  CHECK(layersOf(p)[2]["id"] == L0);
  applyChecked(p, {{"op", "layer.reorder"}, {"layerId", G}, {"index", 0}}, ok);
  CHECK(ok);
  CHECK(layersOf(p)[0]["id"] == G);
  applyChecked(p, {{"op", "layer.reorder"}, {"layerId", GA}, {"index", 1}}, ok);
  CHECK(ok);
  CHECK(layersOf(p)[0]["layers"][1]["id"] == GA);
  applyChecked(p, {{"op", "layer.reorder"}, {"layerId", L1}, {"index", 1}}, ok);  // same place
  CHECK(ok);

  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", L0}, {"index", 4}}));
  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", L0}, {"index", -1}}));
  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", GA}, {"index", 2}}));  // group has 2 layers
  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", L0}, {"index", 1.0}}));
  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", L0}}));
  CHECK(rejected(p, {{"op", "layer.reorder"}, {"layerId", gen::ulid(999, 'M')}, {"index", 0}}));
}

TEST("ops: layer.update sets fields; inverse restores old values and removes new ones") {
  json p = richProject();
  layersOf(p)[0]["locked"] = true;  // update is allowed on a locked layer
  bool ok = false;
  const json set = {{"name", "Title"}, {"visible", false}, {"locked", false}, {"label", 3}, {"blendMode", "screen"},
                    {"parentId", L1}};
  const json inv = applyChecked(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", set}}, ok);
  CHECK(ok);
  const json& l = layersOf(p)[0];
  CHECK(l["name"] == "Title");
  CHECK(l["visible"] == false);
  CHECK(l["locked"] == false);
  CHECK(l["label"] == 3);
  CHECK(l["blendMode"] == "screen");
  CHECK(l["parentId"] == L1);
  const json oldSet = {{"name", "Shape " + L0.substr(L0.size() - 4)},
                       {"visible", true},
                       {"locked", true},
                       {"label", nullptr},
                       {"blendMode", nullptr},
                       {"parentId", nullptr}};
  CHECK(inv == json({{"op", "layer.update"}, {"layerId", L0}, {"set", oldSet}}));

  // null clears optional fields.
  applyChecked(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", {{"label", nullptr}, {"parentId", nullptr}}}}, ok);
  CHECK(ok);
  CHECK(!layersOf(p)[0].contains("label"));
  CHECK(!layersOf(p)[0].contains("parentId"));
  applyChecked(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", json::object()}}, ok);
  CHECK(ok);
  // Every blend mode of the schema is accepted.
  for (const char* m : {"normal", "multiply", "screen", "overlay", "add", "darken", "lighten", "difference", "softLight",
                        "hardLight", "colorDodge", "colorBurn", "hue", "saturation", "color", "luminosity"}) {
    CHECK(!rejected(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", {{"blendMode", m}}}}));
  }
  // Nested layers can be parented to their siblings in the group.
  applyChecked(p, {{"op", "layer.update"}, {"layerId", GB}, {"set", {{"parentId", nullptr}}}}, ok);
  CHECK(ok);
  applyChecked(p, {{"op", "layer.update"}, {"layerId", GA}, {"set", {{"parentId", GB}}}}, ok);
  CHECK(ok);
}

TEST("ops: layer.update rejections") {
  json p = richProject();
  auto upd = [](const std::string& id, const json& set) {
    return json{{"op", "layer.update"}, {"layerId", id}, {"set", set}};
  };
  CHECK(!rejected(p, upd(L0, {{"name", ""}})));  // schema allows any string
  CHECK(rejected(p, upd(L0, {{"name", 5}})));
  CHECK(rejected(p, upd(L0, {{"name", nullptr}})));
  CHECK(rejected(p, json(42)));                       // not an object
  CHECK(rejected(p, json{{"op", 7}}));                  // op is not a string
  CHECK(rejected(p, json{{"op", "ops.batch"}, {"ops", json::array({42})}}));
  CHECK(rejected(p, upd(L0, {{"visible", "yes"}})));
  CHECK(rejected(p, upd(L0, {{"visible", nullptr}})));
  CHECK(rejected(p, upd(L0, {{"locked", 1}})));
  CHECK(rejected(p, upd(L0, {{"label", 16}})));
  CHECK(rejected(p, upd(L0, {{"label", -1}})));
  CHECK(rejected(p, upd(L0, {{"label", 1.5}})));
  CHECK(rejected(p, upd(L0, {{"label", "1"}})));
  CHECK(rejected(p, upd(L0, {{"blendMode", "bogus"}})));
  CHECK(rejected(p, upd(L0, {{"blendMode", 1}})));
  CHECK(rejected(p, upd(L0, {{"parentId", L0}})));                   // itself
  CHECK(rejected(p, upd(L0, {{"parentId", GA}})));                   // not a sibling
  CHECK(rejected(p, upd(GA, {{"parentId", L0}})));                   // not a sibling
  CHECK(rejected(p, upd(L0, {{"parentId", gen::ulid(999, 'M')}})));  // missing
  CHECK(rejected(p, upd(L0, {{"parentId", 7}})));
  CHECK(rejected(p, upd(GA, {{"parentId", GB}})));  // GB → GA already: cycle
  CHECK(rejected(p, upd(L0, {{"solo", true}})));    // unknown field
  CHECK(rejected(p, upd(L0, {{"name", "ok"}, {"time", 1}})));
  CHECK(rejected(p, {{"op", "layer.update"}, {"layerId", L0}, {"set", "name"}}));
  CHECK(rejected(p, {{"op", "layer.update"}, {"layerId", L0}}));
  CHECK(rejected(p, upd(gen::ulid(999, 'M'), {{"name", "x"}})));

  // Longer cycle: L0 → L1 → L2, then L2 → L0 is refused.
  evo::applyOp(p, upd(L0, {{"parentId", L1}}));
  evo::applyOp(p, upd(L1, {{"parentId", L2}}));
  CHECK(rejected(p, upd(L2, {{"parentId", L0}})));
  CHECK(!rejected(p, upd(G, {{"parentId", L0}})));
}

TEST("ops: ops.batch applies in order, inverts in reverse, rolls back on failure") {
  json p = richProject();
  const json batch = {
      {"op", "ops.batch"},
      {"ops",
       {{{"op", "layer.move"}, {"layerId", L0}, {"offset", 100}},
        {{"op", "layer.update"}, {"layerId", L0}, {"set", {{"locked", true}}}},
        {{"op", "ops.batch"},
         {"ops",
          {{{"op", "layer.reorder"}, {"layerId", L2}, {"index", 0}},
           {{"op", "layer.duplicate"}, {"layerId", L2}, {"newIds", gen::newIdsFor(layersOf(p)[2], 1)}}}}}}}};
  bool ok = false;
  const json inv = applyChecked(p, batch, ok);
  CHECK(ok);
  CHECK(inv["op"] == "ops.batch");
  CHECK(inv["ops"].size() == 3);
  CHECK(inv["ops"][0]["op"] == "ops.batch");
  CHECK(inv["ops"][0]["ops"][0]["op"] == "layer.remove");
  CHECK(inv["ops"][0]["ops"][1]["op"] == "layer.reorder");
  CHECK(inv["ops"][1]["op"] == "layer.update");
  CHECK(inv["ops"][2]["op"] == "layer.move");
  CHECK(layersOf(p).size() == 5);

  applyChecked(p, {{"op", "ops.batch"}, {"ops", json::array()}}, ok);
  CHECK(ok);

  // The last op fails (L0 is locked now): nothing of the batch stays applied.
  const json failing = {{"op", "ops.batch"},
                        {"ops",
                         {{{"op", "layer.update"}, {"layerId", L1}, {"set", {{"name", "Changed"}}}},
                          {{"op", "ops.batch"}, {"ops", {{{"op", "layer.reorder"}, {"layerId", L1}, {"index", 4}}}}},
                          {{"op", "layer.move"}, {"layerId", L0}, {"offset", 1}}}}};
  CHECK(rejected(p, failing));
  CHECK(rejected(p, {{"op", "ops.batch"}, {"ops", {{{"op", "layer.update"}, {"layerId", L1}, {"set", {{"name", "x"}}}},
                                                   {{"op", "nope"}}}}}));
  CHECK(rejected(p, {{"op", "ops.batch"}, {"ops", "x"}}));
  CHECK(rejected(p, {{"op", "ops.batch"}}));

  // In a transaction the batch is undone like any other op.
  json q = richProject();
  const std::string before = q.dump();
  const json txInv = evo::applyTx(q, {{"label", "b"}, {"ops", {batch}}});
  evo::applyTx(q, txInv);
  CHECK(q.dump() == before);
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
