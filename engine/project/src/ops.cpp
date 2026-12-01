#include "evo/ops.h"

#include <algorithm>
#include <functional>
#include <set>

namespace evo {

namespace {

struct LayerRef {
  json* container;  // the array that holds the layer
  size_t index;
  json& layer() const { return (*container)[index]; }
};

bool findIn(json& layers, const std::string& id, LayerRef& out) {
  for (size_t i = 0; i < layers.size(); ++i) {
    json& l = layers[i];
    if (l["id"] == id) {
      out = {&layers, i};
      return true;
    }
    if (l.contains("layers") && findIn(l["layers"], id, out)) return true;
  }
  return false;
}

LayerRef findLayer(json& project, const std::string& id) {
  LayerRef ref{nullptr, 0};
  for (json& c : project["compositions"]) {
    if (findIn(c["layers"], id, ref)) return ref;
  }
  throw OpError("layer not found: " + id);
}

bool idExists(json& project, const std::string& id) {
  LayerRef ref{nullptr, 0};
  for (json& c : project["compositions"]) {
    if (findIn(c["layers"], id, ref)) return true;
  }
  return false;
}

/// Maximum depth of nested groups (PROJECT_MODEL §4.1). The loader and the
/// renderer ignore anything deeper; layer.add refuses to create it.
constexpr int kMaxGroupNesting = 32;

/// Group nesting below `layer` (0 for a non-group), counting at most limit+1.
int subtreeDepth(const json& layer, int limit) {
  if (!layer.is_object() || layer.value("kind", "") != "group") return 0;
  if (limit < 0) return 1;
  int deepest = 0;
  const auto it = layer.find("layers");
  if (it != layer.end() && it->is_array()) {
    for (const json& c : *it) deepest = std::max(deepest, subtreeDepth(c, limit - 1));
  }
  return 1 + deepest;
}

/// Number of groups enclosing the group `groupId` plus one (its own level), or
/// 0 if not found within the nesting cap.
int groupLevel(const json& layers, const std::string& groupId, int level) {
  if (!layers.is_array() || level > kMaxGroupNesting) return 0;
  for (const json& l : layers) {
    if (!l.is_object()) continue;
    if (l.value("id", "") == groupId) return level + 1;
    const auto it = l.find("layers");
    if (it != l.end()) {
      if (const int found = groupLevel(*it, groupId, level + 1)) return found;
    }
  }
  return 0;
}

json* containerFor(json& project, const json& op) {
  if (op.contains("groupId")) {
    json& g = findLayer(project, op["groupId"].get<std::string>()).layer();
    if (g["kind"] != "group") throw OpError("groupId is not a group");
    return &g["layers"];
  }
  const auto cid = op.at("compositionId").get<std::string>();
  for (json& c : project["compositions"]) {
    if (c["id"] == cid) return &c["layers"];
  }
  throw OpError("composition not found: " + cid);
}

/// Resolves "a.b.c" inside a layer; creates nothing.
json* propAt(json& layer, const std::string& path, bool mustExist = true) {
  json* cur = &layer;
  size_t start = 0;
  while (start <= path.size()) {
    const size_t dot = path.find('.', start);
    const std::string part = path.substr(start, dot == std::string::npos ? std::string::npos : dot - start);
    if (!cur->is_object() || !cur->contains(part)) {
      if (mustExist) throw OpError("property not found: " + path);
      return nullptr;
    }
    cur = &(*cur)[part];
    if (dot == std::string::npos) break;
    start = dot + 1;
  }
  return cur;
}

/// Shape of a value: number, or array of N numbers (strings for text).
bool sameShape(const json& a, const json& b) {
  if (a.is_number() && b.is_number()) return true;
  if (a.is_string() && b.is_string()) return true;
  if (a.is_array() && b.is_array()) return a.size() == b.size();
  if (a.is_object() && b.is_object()) return true;  // paths
  return false;
}

const json& sampleValue(const json& prop) {
  if (prop.contains("value")) return prop["value"];
  return prop["keys"][0]["v"];
}

json removeOp(const std::string& layerId) { return {{"op", "layer.remove"}, {"layerId", layerId}}; }

json propReplace(const std::string& layerId, const std::string& prop, const json& value) {
  return {{"op", "prop.replace"}, {"layerId", layerId}, {"prop", prop}, {"json", value}};
}

void validateEase(const json& k) {
  if (k.value("interp", "linear") != "bezier") return;
  if (!k.contains("ease") || !k["ease"].is_array() || k["ease"].size() != 4) {
    throw OpError("bezier key needs ease[4]");
  }
  const double x1 = k["ease"][0], x2 = k["ease"][2];
  if (x1 < 0 || x1 > 1 || x2 < 0 || x2 > 1) throw OpError("ease x must be in [0, 1]");
}

// ---- Helpers for the step-06 operations (PROJECT_MODEL.md §9.1) ----------

const json& field(const json& op, const char* key) {
  if (!op.is_object() || !op.contains(key)) throw OpError(std::string("missing field ") + key);
  return op[key];
}

std::string stringField(const json& op, const char* key) {
  const json& v = field(op, key);
  if (!v.is_string()) throw OpError(std::string(key) + " must be a string");
  return v.get<std::string>();
}

int64_t intField(const json& op, const char* key) {
  const json& v = field(op, key);
  if (!v.is_number_integer()) throw OpError(std::string(key) + " must be an integer");
  return v.get<int64_t>();
}

/// ULID shape from the schema: ^[0-7][0-9A-HJKMNP-TV-Z]{25}$.
bool isUlid(const std::string& s) {
  static const std::string kCrockford = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
  if (s.size() != 26 || s[0] < '0' || s[0] > '7') return false;
  for (char c : s) {
    if (kCrockford.find(c) == std::string::npos) return false;
  }
  return true;
}

/// Every string stored under an "id" key inside `j`, at any depth.
void collectIds(const json& j, std::vector<std::string>& out) {
  if (j.is_object()) {
    for (auto it = j.begin(); it != j.end(); ++it) {
      if (it.key() == "id" && it->is_string()) {
        out.push_back(it->get<std::string>());
      } else {
        collectIds(*it, out);
      }
    }
  } else if (j.is_array()) {
    for (const json& e : j) collectIds(e, out);
  }
}

/// Replaces ids (and the parentIds of nested group layers) through `newIds`.
/// The root layer keeps its parentId: the copy is a sibling of the original.
void remapIds(json& j, const json& newIds, bool root) {
  if (j.is_object()) {
    for (auto it = j.begin(); it != j.end(); ++it) {
      if (it.key() == "id" && it->is_string()) {
        *it = newIds[it->get<std::string>()];
      } else if (it.key() == "parentId" && it->is_string()) {
        if (!root && newIds.contains(it->get<std::string>())) *it = newIds[it->get<std::string>()];
      } else {
        remapIds(*it, newIds, false);
      }
    }
  } else if (j.is_array()) {
    for (json& e : j) remapIds(e, newIds, false);
  }
}

/// Copy of `layer` with every id replaced through op.newIds, after checking
/// that the map covers exactly the subtree's ids with fresh, unique ULIDs.
json copyWithNewIds(const json& project, const json& layer, const json& op) {
  if (!op.contains("newIds") || !op["newIds"].is_object()) throw OpError("newIds must be an object");
  const json& newIds = op["newIds"];
  std::vector<std::string> olds;
  collectIds(layer, olds);
  const std::set<std::string> oldSet(olds.begin(), olds.end());
  for (const std::string& id : olds) {
    if (!newIds.contains(id)) throw OpError("newIds: no new id for " + id);
  }
  std::vector<std::string> all;
  collectIds(project, all);
  const std::set<std::string> used(all.begin(), all.end());
  std::set<std::string> seen;
  for (auto it = newIds.begin(); it != newIds.end(); ++it) {
    if (!oldSet.count(it.key())) throw OpError("newIds: unknown id " + it.key());
    if (!it->is_string() || !isUlid(it->get<std::string>())) throw OpError("newIds: invalid new id for " + it.key());
    const std::string v = it->get<std::string>();
    if (!seen.insert(v).second) throw OpError("newIds: duplicate new id " + v);
    if (used.count(v)) throw OpError("newIds: id already in use " + v);
  }
  json copy = layer;
  remapIds(copy, newIds, true);
  return copy;
}

const json* siblingById(const json& container, const std::string& id) {
  for (const json& s : container) {
    if (s.contains("id") && s["id"] == id) return &s;
  }
  return nullptr;
}

bool isBlendMode(const std::string& m) {
  static const char* kModes[] = {"normal",  "multiply",   "screen",    "overlay",   "add",        "darken",
                                 "lighten", "difference", "softLight", "hardLight", "colorDodge", "colorBurn",
                                 "hue",     "saturation", "color",     "luminosity"};
  for (const char* k : kModes) {
    if (m == k) return true;
  }
  return false;
}

/// Validates layer.update's `set` for the layer `layerId` in `container`.
/// null clears an optional field (label, blendMode, parentId).
void validateUpdate(const json& set, const json& container, const std::string& layerId) {
  for (auto it = set.begin(); it != set.end(); ++it) {
    const std::string& k = it.key();
    const json& v = *it;
    if (k == "name") {
      if (!v.is_string()) throw OpError("name must be a string");
    } else if (k == "visible" || k == "locked") {
      if (!v.is_boolean()) throw OpError(k + " must be a boolean");
    } else if (k == "label") {
      if (v.is_null()) continue;
      if (!v.is_number_integer() || v.get<int64_t>() < 0 || v.get<int64_t>() > 15) {
        throw OpError("label must be an integer 0..15");
      }
    } else if (k == "blendMode") {
      if (v.is_null()) continue;
      if (!v.is_string() || !isBlendMode(v.get<std::string>())) throw OpError("unknown blendMode");
    } else if (k == "parentId") {
      if (v.is_null()) continue;
      if (!v.is_string()) throw OpError("parentId must be a string or null");
      const std::string parent = v.get<std::string>();
      if (parent == layerId) throw OpError("layer cannot be its own parent");
      if (!siblingById(container, parent)) throw OpError("parent must be a sibling layer: " + parent);
      // Walk up from the new parent; reaching the layer means a cycle.
      std::string cur = parent;
      for (size_t steps = 0; steps <= container.size(); ++steps) {
        if (cur == layerId) throw OpError("parenting cycle");
        const json* s = siblingById(container, cur);
        if (!s || !s->contains("parentId") || !(*s)["parentId"].is_string()) break;
        cur = (*s)["parentId"].get<std::string>();
      }
    } else {
      throw OpError("layer.update: unknown field " + k);
    }
  }
}

}  // namespace

json applyOp(json& project, const json& op) {
  if (!op.is_object() || !op.contains("op") || !op["op"].is_string()) {
    throw OpError("op must be an object with a string \"op\"");
  }
  const std::string name = op["op"].get<std::string>();

  if (name == "layer.add") {
    const json& layer = op.at("layer");
    const auto id = layer.at("id").get<std::string>();
    if (idExists(project, id)) throw OpError("duplicate layer id " + id);
    const auto& t = layer.at("time");
    if (!(t.at("in").get<int64_t>() < t.at("out").get<int64_t>())) throw OpError("in must be < out");
    json* arr = containerFor(project, op);
    int level = 0;
    if (op.contains("groupId")) {
      for (const json& c : project["compositions"]) {
        level = std::max(level, groupLevel(c["layers"], op["groupId"].get<std::string>(), 0));
      }
    }
    if (level + subtreeDepth(layer, kMaxGroupNesting) > kMaxGroupNesting) {
      throw OpError("groups may be nested at most " + std::to_string(kMaxGroupNesting) + " deep");
    }
    const size_t index = std::min<size_t>(op.value("index", size_t(0)), arr->size());
    arr->insert(arr->begin() + std::ptrdiff_t(index), layer);
    return removeOp(id);
  }

  if (name == "layer.remove") {
    const auto id = op.at("layerId").get<std::string>();
    LayerRef ref = findLayer(project, id);
    // Refuse if a sibling is parented to this layer (would dangle).
    for (const json& s : *ref.container) {
      if (s.value("parentId", "") == id) throw OpError("layer is a parent of " + s["id"].get<std::string>());
    }
    json inverse = {{"op", "layer.add"}, {"index", ref.index}, {"layer", ref.layer()}};
    // Remember where it lived: group or composition.
    bool placed = false;
    for (json& c : project["compositions"]) {
      if (&c["layers"] == ref.container) {
        inverse["compositionId"] = c["id"];
        placed = true;
      }
    }
    if (!placed) {
      // Container is a group's "layers": find the owning group.
      std::function<bool(json&)> owner = [&](json& layers) {
        for (json& l : layers) {
          if (l.contains("layers")) {
            if (&l["layers"] == ref.container) {
              inverse["groupId"] = l["id"];
              return true;
            }
            if (owner(l["layers"])) return true;
          }
        }
        return false;
      };
      for (json& c : project["compositions"]) {
        if (owner(c["layers"])) break;
      }
    }
    ref.container->erase(ref.container->begin() + std::ptrdiff_t(ref.index));
    return inverse;
  }

  if (name == "layer.move") {
    json& l = findLayer(project, op.at("layerId").get<std::string>()).layer();
    if (l.value("locked", false)) throw OpError("layer is locked");
    const json old = l["time"]["offset"];
    l["time"]["offset"] = op.at("offset").get<int64_t>();
    return {{"op", "layer.move"}, {"layerId", op["layerId"]}, {"offset", old}};
  }

  if (name == "layer.trim") {
    json& l = findLayer(project, op.at("layerId").get<std::string>()).layer();
    if (l.value("locked", false)) throw OpError("layer is locked");
    json& t = l["time"];
    const int64_t in = op.contains("in") ? op["in"].get<int64_t>() : t["in"].get<int64_t>();
    const int64_t out = op.contains("out") ? op["out"].get<int64_t>() : t["out"].get<int64_t>();
    if (!(in < out)) throw OpError("in must be < out");
    json inverse = {{"op", "layer.trim"}, {"layerId", op["layerId"]}, {"in", t["in"]}, {"out", t["out"]}};
    t["in"] = in;
    t["out"] = out;
    return inverse;
  }

  if (name == "prop.set" || name == "prop.replace") {
    const auto layerId = op.at("layerId").get<std::string>();
    const auto path = op.at("prop").get<std::string>();
    json& l = findLayer(project, layerId).layer();
    json* p = propAt(l, path);
    json next = name == "prop.set" ? json{{"value", op.at("value")}} : op.at("json");
    if (name == "prop.set" && !sameShape(sampleValue(*p), op["value"])) throw OpError("value type mismatch");
    json inverse = propReplace(layerId, path, *p);
    *p = std::move(next);
    return inverse;
  }

  if (name == "key.set") {
    const auto layerId = op.at("layerId").get<std::string>();
    const auto path = op.at("prop").get<std::string>();
    json& l = findLayer(project, layerId).layer();
    json* p = propAt(l, path);
    if (!sameShape(sampleValue(*p), op.at("v"))) throw OpError("value type mismatch");
    validateEase(op);
    json inverse = propReplace(layerId, path, *p);

    json key = {{"id", op.at("keyId")}, {"t", op.at("t").get<int64_t>()}, {"v", op["v"]}};
    key["interp"] = op.value("interp", "linear");
    if (op.contains("ease")) key["ease"] = op["ease"];
    if (!p->contains("keys")) *p = json{{"keys", json::array()}};
    json& keys = (*p)["keys"];
    const int64_t t = key["t"];
    auto it = std::find_if(keys.begin(), keys.end(), [&](const json& k) { return k["t"].get<int64_t>() >= t; });
    if (it != keys.end() && (*it)["t"].get<int64_t>() == t) {
      key["id"] = (*it)["id"];  // updating keeps the key's identity
      *it = std::move(key);
    } else {
      keys.insert(it, std::move(key));
    }
    return inverse;
  }

  if (name == "key.remove") {
    const auto layerId = op.at("layerId").get<std::string>();
    const auto path = op.at("prop").get<std::string>();
    json& l = findLayer(project, layerId).layer();
    json* p = propAt(l, path);
    if (!p->contains("keys")) throw OpError("property is not animated");
    json& keys = (*p)["keys"];
    const int64_t t = op.at("t").get<int64_t>();
    auto it = std::find_if(keys.begin(), keys.end(), [&](const json& k) { return k["t"].get<int64_t>() == t; });
    if (it == keys.end()) throw OpError("no key at t");
    json inverse = propReplace(layerId, path, *p);
    if (keys.size() == 1) {
      *p = json{{"value", (*it)["v"]}};  // last key: property becomes static with its value
    } else {
      keys.erase(it);
    }
    return inverse;
  }

  if (name == "layer.split") {
    const auto layerId = stringField(op, "layerId");
    const int64_t at = intField(op, "at");
    LayerRef ref = findLayer(project, layerId);
    json& l = ref.layer();
    if (l.value("locked", false)) throw OpError("layer is locked");
    json& t = l["time"];
    const int64_t in = t["in"].get<int64_t>(), out = t["out"].get<int64_t>();
    if (!(in < at && at < out)) throw OpError("split point must be inside (in, out)");
    json copy = copyWithNewIds(project, l, op);
    copy["time"]["in"] = at;
    t["out"] = at;
    const std::string copyId = copy["id"].get<std::string>();
    ref.container->insert(ref.container->begin() + std::ptrdiff_t(ref.index), std::move(copy));  // above
    json inverseOps = json::array();
    inverseOps.push_back(removeOp(copyId));
    inverseOps.push_back({{"op", "layer.trim"}, {"layerId", layerId}, {"in", in}, {"out", out}});
    return {{"op", "ops.batch"}, {"ops", std::move(inverseOps)}};
  }

  if (name == "layer.duplicate") {
    const auto layerId = stringField(op, "layerId");
    LayerRef ref = findLayer(project, layerId);
    size_t index = ref.index;  // default: directly above the original
    if (op.contains("index")) {
      const int64_t i = intField(op, "index");
      if (i < 0 || i > int64_t(ref.container->size())) throw OpError("index out of range");
      index = size_t(i);
    }
    json copy = copyWithNewIds(project, ref.layer(), op);
    const std::string copyId = copy["id"].get<std::string>();
    ref.container->insert(ref.container->begin() + std::ptrdiff_t(index), std::move(copy));
    return removeOp(copyId);
  }

  if (name == "layer.reorder") {
    const auto layerId = stringField(op, "layerId");
    const int64_t i = intField(op, "index");
    LayerRef ref = findLayer(project, layerId);
    if (i < 0 || i >= int64_t(ref.container->size())) throw OpError("index out of range");
    json l = std::move(ref.layer());
    ref.container->erase(ref.container->begin() + std::ptrdiff_t(ref.index));
    ref.container->insert(ref.container->begin() + std::ptrdiff_t(i), std::move(l));
    return {{"op", "layer.reorder"}, {"layerId", layerId}, {"index", ref.index}};
  }

  if (name == "layer.update") {
    const auto layerId = stringField(op, "layerId");
    const json& set = field(op, "set");
    if (!set.is_object()) throw OpError("set must be an object");
    LayerRef ref = findLayer(project, layerId);
    validateUpdate(set, *ref.container, layerId);
    json& l = ref.layer();
    json old = json::object();
    for (auto it = set.begin(); it != set.end(); ++it) {
      old[it.key()] = l.contains(it.key()) ? l[it.key()] : json(nullptr);  // null: field was absent
      if (it->is_null()) {
        l.erase(it.key());
      } else {
        l[it.key()] = *it;
      }
    }
    return {{"op", "layer.update"}, {"layerId", layerId}, {"set", std::move(old)}};
  }

  if (name == "ops.batch") {
    const json& ops = field(op, "ops");
    if (!ops.is_array()) throw OpError("ops must be an array");
    json inverses = json::array();
    try {
      for (const json& o : ops) inverses.push_back(applyOp(project, o));
    } catch (...) {
      for (auto it = inverses.rbegin(); it != inverses.rend(); ++it) applyOp(project, *it);
      throw;
    }
    std::reverse(inverses.begin(), inverses.end());
    return {{"op", "ops.batch"}, {"ops", std::move(inverses)}};
  }

  throw OpError("unknown op " + name);
}

json applyTx(json& project, const json& tx) {
  json inverses = json::array();
  try {
    for (const json& op : tx.at("ops")) inverses.push_back(applyOp(project, op));
  } catch (...) {
    for (auto it = inverses.rbegin(); it != inverses.rend(); ++it) applyOp(project, *it);
    throw;
  }
  std::reverse(inverses.begin(), inverses.end());
  return {{"label", tx.value("label", "")}, {"ops", std::move(inverses)}};
}

}  // namespace evo
