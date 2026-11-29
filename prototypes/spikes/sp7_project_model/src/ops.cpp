#include "evo/ops.h"

#include <algorithm>
#include <functional>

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

}  // namespace

json applyOp(json& project, const json& op) {
  const std::string name = op.at("op").get<std::string>();

  if (name == "layer.add") {
    const json& layer = op.at("layer");
    const auto id = layer.at("id").get<std::string>();
    if (idExists(project, id)) throw OpError("duplicate layer id " + id);
    const auto& t = layer.at("time");
    if (!(t.at("in").get<int64_t>() < t.at("out").get<int64_t>())) throw OpError("in must be < out");
    json* arr = containerFor(project, op);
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
