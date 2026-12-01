// Deterministic project and transaction generators shared by SP-7 tests,
// the crash test and the benchmark. tx(seed, seq, project) depends only on
// its arguments, so replaying 1..N reproduces the exact same project.
#pragma once

#include <cstdint>
#include <random>
#include <string>
#include <vector>

#include "evo/ops.h"

namespace gen {

using evo::json;
constexpr int64_t S = 705'600'000;  // ticks per second

inline std::string ulid(uint64_t n, char tag = 'G') {
  static const char* kCrockford = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
  std::string s(22, '0');
  for (int i = 21; i >= 0; --i) {
    s[i] = kCrockford[n % 32];
    n /= 32;
  }
  return std::string("01J") + tag + s;
}

inline json staticTransform(double x, double y) {
  return {{"anchor", {{"value", {0, 0}}}},
          {"position", {{"value", {x, y}}}},
          {"scale", {{"value", {1, 1}}}},
          {"rotation", {{"value", 0}}},
          {"opacity", {{"value", 1}}}};
}

inline json shapeLayer(const std::string& id, int64_t offset, int64_t out) {
  return {{"id", id},
          {"kind", "shape"},
          {"name", "Shape " + id.substr(id.size() - 4)},
          {"visible", true},
          {"locked", false},
          {"time", {{"offset", offset}, {"in", 0}, {"out", out}}},
          {"transform", staticTransform(540, 960)},
          {"shape", {{"geometry", {{"type", "ellipse"}, {"size", {{"value", {300, 300}}}}}}}}};
}

/// A project with `layers` shape layers and `keysTotal` keyframes spread over
/// position/rotation/opacity across `seconds` of timeline.
inline json project(int layers, int keysTotal, int seconds, uint32_t seed = 1) {
  std::mt19937 rng(seed);
  std::uniform_real_distribution<double> u(0, 1);
  json comp = {{"id", ulid(1, 'C')},
               {"name", "Main"},
               {"width", 1080},
               {"height", 1920},
               {"frameRate", {{"num", 30}, {"den", 1}}},
               {"duration", int64_t(seconds) * S},
               {"background", {0, 0, 0, 1}},
               {"markers", json::array()},
               {"layers", json::array()}};
  const int keysPerLayer = layers > 0 ? keysTotal / layers : 0;
  for (int i = 0; i < layers; ++i) {
    json l = shapeLayer(ulid(100 + i, 'M'), 0, int64_t(seconds) * S);
    const char* props[] = {"position", "rotation", "opacity"};
    for (int p = 0; p < 3; ++p) {
      const int n = keysPerLayer / 3 + (p == 0 ? keysPerLayer % 3 : 0);
      if (n == 0) continue;
      json keys = json::array();
      for (int k = 0; k < n; ++k) {
        const int64_t t = int64_t(seconds) * S * k / std::max(1, n);
        json v = p == 0 ? json{u(rng) * 1080, u(rng) * 1920} : p == 1 ? json(u(rng) * 360) : json(u(rng));
        keys.push_back({{"id", ulid(1'000'000 + i * 10'000 + p * 3'000 + k, 'K')},
                        {"t", t},
                        {"v", v},
                        {"interp", "bezier"},
                        {"ease", {0.42, 0, 0.58, 1}}});
      }
      l["transform"][props[p]] = {{"keys", keys}};
    }
    comp["layers"].push_back(l);
  }
  return {{"format", "evolion.project"},
          {"schemaVersion", 1},
          {"id", ulid(1, 'P')},
          {"meta", {{"name", "SP-7"}, {"createdAt", "2026-11-29T00:00:00Z"}, {"modifiedAt", "2026-11-29T00:00:00Z"}, {"appVersion", "sp7"}}},
          {"settings", {{"colorSpace", "srgb"}, {"audioSampleRate", 48000}, {"previewQuality", "auto"}}},
          {"assets", json::array()},
          {"compositions", {comp}},
          {"mainCompositionId", comp["id"]}};
}

/// Random but valid transaction number `seq` for the current project state.
inline void collectIds(const json& j, std::vector<std::string>& out) {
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

/// newIds for copying `layer`: every id in its subtree → a fresh ULID derived
/// from `base` (unique per generated op).
inline json newIdsFor(const json& layer, uint64_t base) {
  std::vector<std::string> ids;
  collectIds(layer, ids);
  json m = json::object();
  uint64_t j = 0;
  for (const std::string& id : ids) m[id] = ulid(base * 4096 + j++, 'N');
  return m;
}

/// A group of two shape layers, the second parented to the first.
inline json groupLayer(uint64_t n, int64_t offset) {
  json a = shapeLayer(ulid(n, 'B'), 0, 3 * S);
  json b = shapeLayer(ulid(n, 'D'), 0, 3 * S);
  b["parentId"] = a["id"];
  b["transform"]["rotation"] = {{"keys",
                                 {{{"id", ulid(n, 'E')}, {"t", 0}, {"v", 0}, {"interp", "linear"}},
                                  {{"id", ulid(n, 'F')}, {"t", S}, {"v", 90}, {"interp", "linear"}}}}};
  return {{"id", ulid(n, 'A')},
          {"kind", "group"},
          {"name", "Group"},
          {"visible", true},
          {"locked", false},
          {"time", {{"offset", offset}, {"in", 0}, {"out", 3 * S}}},
          {"transform", staticTransform(540, 960)},
          {"layers", {a, b}}};
}

/// Builds one random valid op for `state` (ops on the top-level layers of the
/// first composition), applies it to `state` and returns it. `uid` is unique
/// per generated op and seeds every new id it creates. An op the state rejects
/// (locked layer, parent removal, parenting cycle…) is replaced by unlocking.
inline json randomOp(json& state, std::mt19937_64& rng, uint64_t uid, int depth) {
  std::uniform_real_distribution<double> u(0, 1);
  const std::string compId = state["compositions"][0]["id"];
  const json& ls = state["compositions"][0]["layers"];
  const double r = u(rng);
  json op;
  std::string id;
  if (ls.empty() || r < 0.04) {
    const int64_t offset = int64_t(rng() % 300) * (S / 30);
    op = {{"op", "layer.add"},
          {"compositionId", compId},
          {"index", ls.empty() ? 0 : rng() % (ls.size() + 1)},
          {"layer", u(rng) < 0.3 ? groupLayer(uid, offset) : shapeLayer(ulid(uid, 'A'), offset, 3 * S)}};
  } else {
    const json& l = ls[rng() % ls.size()];
    id = l["id"];
    const char* props[] = {"transform.position", "transform.rotation", "transform.opacity", "transform.scale"};
    const std::string prop = props[rng() % 4];
    auto value = [&]() -> json {
      if (prop == "transform.position") return {u(rng) * 1080, u(rng) * 1920};
      if (prop == "transform.scale") return {u(rng) * 2, u(rng) * 2};
      if (prop == "transform.rotation") return u(rng) * 720 - 360;
      return u(rng);
    };
    if (r < 0.28) {
      op = {{"op", "layer.move"}, {"layerId", id}, {"offset", int64_t(rng() % 600) * (S / 30) - 60 * (S / 30)}};
    } else if (r < 0.38) {
      const int64_t in = int64_t(rng() % 90) * (S / 30);
      op = {{"op", "layer.trim"}, {"layerId", id}, {"in", in}, {"out", in + int64_t(1 + rng() % 300) * (S / 30)}};
    } else if (r < 0.58) {
      json k = {{"op", "key.set"},
                {"layerId", id},
                {"prop", prop},
                {"keyId", ulid(uid, 'H')},  // 'K' ids belong to project()
                {"t", int64_t(rng() % 300) * (S / 30)},
                {"v", value()}};
      if (u(rng) < 0.5) {
        k["interp"] = "bezier";
        k["ease"] = {u(rng), u(rng) * 2 - 0.5, u(rng), u(rng) * 2 - 0.5};
      }
      op = k;
    } else if (r < 0.64) {
      op = {{"op", "prop.set"}, {"layerId", id}, {"prop", prop}, {"value", value()}};
    } else if (r < 0.68) {
      // key.remove on an animated property, else fall back to a move.
      const json& p = l["transform"][prop.substr(10)];
      if (p.contains("keys")) {
        const json& keys = p["keys"];
        op = {{"op", "key.remove"}, {"layerId", id}, {"prop", prop}, {"t", keys[rng() % keys.size()]["t"]}};
      } else {
        op = {{"op", "layer.move"}, {"layerId", id}, {"offset", int64_t(0)}};
      }
    } else if (r < 0.72) {
      const int64_t in = l["time"]["in"], out = l["time"]["out"];
      const int64_t at = out - in >= 2 ? in + 1 + int64_t(rng() % uint64_t(out - in - 1)) : in;  // in: rejected
      op = {{"op", "layer.split"}, {"layerId", id}, {"at", at}, {"newIds", newIdsFor(l, uid)}};
    } else if (r < 0.75) {
      op = {{"op", "layer.duplicate"}, {"layerId", id}, {"newIds", newIdsFor(l, uid)}};
      if (u(rng) < 0.5) op["index"] = rng() % (ls.size() + 1);
    } else if (r < 0.80) {
      op = {{"op", "layer.reorder"}, {"layerId", id}, {"index", rng() % ls.size()}};
    } else if (r < 0.89) {
      static const char* kModes[] = {"normal", "multiply", "screen", "overlay", "softLight", "luminosity"};
      json set = json::object();
      if (u(rng) < 0.3) set["name"] = "Renamed " + std::to_string(uid);
      if (u(rng) < 0.3) set["visible"] = u(rng) < 0.5;
      if (u(rng) < 0.3) set["locked"] = u(rng) < 0.4;
      if (u(rng) < 0.3) set["label"] = u(rng) < 0.2 ? json(nullptr) : json(rng() % 16);
      if (u(rng) < 0.3) set["blendMode"] = u(rng) < 0.2 ? json(nullptr) : json(kModes[rng() % 6]);
      if (u(rng) < 0.3) set["parentId"] = u(rng) < 0.3 ? json(nullptr) : ls[rng() % ls.size()]["id"];
      op = {{"op", "layer.update"}, {"layerId", id}, {"set", set}};
    } else if (r < 0.93 && depth < 2) {
      // A nested batch, built against a scratch copy so its ops stay valid.
      json tmp = state;
      json children = json::array();
      const int n = 1 + int(rng() % 3);
      for (int i = 0; i < n; ++i) children.push_back(randomOp(tmp, rng, uid * 4 + 1 + uint64_t(i), depth + 1));
      op = {{"op", "ops.batch"}, {"ops", children}};
    } else {
      op = {{"op", "layer.remove"}, {"layerId", id}};
    }
  }
  try {
    evo::applyOp(state, op);
  } catch (const evo::OpError&) {
    op = {{"op", "layer.update"}, {"layerId", id}, {"set", {{"locked", false}}}};
    evo::applyOp(state, op);
  }
  return op;
}

/// Random but valid transaction number `seq` for the current project state.
inline json tx(uint32_t seed, int64_t seq, const json& project) {
  std::mt19937_64 rng(uint64_t(seed) * 1'000'003ULL + uint64_t(seq));
  json ops = json::array();
  const int count = 1 + int(rng() % 3);
  json scratch = project;  // check each op against the evolving state
  for (int n = 0; n < count; ++n) ops.push_back(randomOp(scratch, rng, (uint64_t(seq) * 8 + uint64_t(n)) * 64, 0));
  return {{"label", "gen " + std::to_string(seq)}, {"ops", ops}};
}

}  // namespace gen
