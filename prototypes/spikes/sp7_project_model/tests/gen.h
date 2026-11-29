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
inline json tx(uint32_t seed, int64_t seq, const json& project) {
  std::mt19937_64 rng(uint64_t(seed) * 1'000'003ULL + uint64_t(seq));
  std::uniform_real_distribution<double> u(0, 1);
  const std::string compId = project["compositions"][0]["id"];
  json ops = json::array();
  const int count = 1 + int(rng() % 3);
  json scratch = project;  // check each op against the evolving state

  for (int n = 0; n < count; ++n) {
    const json& ls = scratch["compositions"][0]["layers"];
    const double r = u(rng);
    json op;
    if (ls.empty() || r < 0.04) {
      op = {{"op", "layer.add"},
            {"compositionId", compId},
            {"index", ls.empty() ? 0 : rng() % (ls.size() + 1)},
            {"layer", shapeLayer(ulid(uint64_t(seq) * 8 + n, 'A'), int64_t(rng() % 300) * (S / 30), 3 * S)}};
    } else {
      const json& l = ls[rng() % ls.size()];
      const std::string id = l["id"];
      const char* props[] = {"transform.position", "transform.rotation", "transform.opacity", "transform.scale"};
      const std::string prop = props[rng() % 4];
      auto value = [&]() -> json {
        if (prop == "transform.position") return {u(rng) * 1080, u(rng) * 1920};
        if (prop == "transform.scale") return {u(rng) * 2, u(rng) * 2};
        if (prop == "transform.rotation") return u(rng) * 720 - 360;
        return u(rng);
      };
      if (r < 0.40) {
        op = {{"op", "layer.move"}, {"layerId", id}, {"offset", int64_t(rng() % 600) * (S / 30) - 60 * (S / 30)}};
      } else if (r < 0.55) {
        const int64_t in = int64_t(rng() % 90) * (S / 30);
        op = {{"op", "layer.trim"}, {"layerId", id}, {"in", in}, {"out", in + int64_t(1 + rng() % 300) * (S / 30)}};
      } else if (r < 0.85) {
        json k = {{"op", "key.set"},
                  {"layerId", id},
                  {"prop", prop},
                  {"keyId", ulid(uint64_t(seq) * 8 + n, 'K')},
                  {"t", int64_t(rng() % 300) * (S / 30)},
                  {"v", value()}};
        if (u(rng) < 0.5) {
          k["interp"] = "bezier";
          k["ease"] = {u(rng), u(rng) * 2 - 0.5, u(rng), u(rng) * 2 - 0.5};
        }
        op = k;
      } else if (r < 0.92) {
        op = {{"op", "prop.set"}, {"layerId", id}, {"prop", prop}, {"value", value()}};
      } else if (r < 0.97) {
        // key.remove on an animated property, else fall back to a move.
        const json& p = l["transform"][prop.substr(10)];
        if (p.contains("keys")) {
          const json& keys = p["keys"];
          op = {{"op", "key.remove"}, {"layerId", id}, {"prop", prop}, {"t", keys[rng() % keys.size()]["t"]}};
        } else {
          op = {{"op", "layer.move"}, {"layerId", id}, {"offset", int64_t(0)}};
        }
      } else {
        op = {{"op", "layer.remove"}, {"layerId", id}};
      }
    }
    evo::applyOp(scratch, op);  // keeps later ops in this tx consistent
    ops.push_back(op);
  }
  return {{"label", "gen " + std::to_string(seq)}, {"ops", ops}};
}

}  // namespace gen
