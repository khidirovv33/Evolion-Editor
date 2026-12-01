// Loads layers of the main composition from project.json (schema v1).
#include "evo/load.h"

#include <fstream>
#include <stdexcept>

#include "nlohmann/json.hpp"

namespace evo {

using nlohmann::json;

namespace {

template <int N>
std::array<double, N> readValue(const json& j) {
  std::array<double, N> out{};
  if constexpr (N == 1) {
    out[0] = j.get<double>();
  } else {
    for (int i = 0; i < N; ++i) out[i] = j.at(i).get<double>();
  }
  return out;
}

template <int N>
void readTrack(const json& owner, const char* name, Track<N>& track, bool color = false) {
  track.isColor = color;
  if (!owner.contains(name)) return;  // optional property: stays at default (0)
  const json& p = owner.at(name);
  if (p.contains("value")) {
    track.value = readValue<N>(p.at("value"));
  } else {
    for (const json& k : p.at("keys")) {
      const std::string interp = k.value("interp", "linear");
      Ease e;
      if (k.contains("ease")) {
        const json& ez = k.at("ease");
        e = {ez.at(0).get<double>(), ez.at(1).get<double>(), ez.at(2).get<double>(), ez.at(3).get<double>()};
      }
      track.addKey(k.at("t").get<Ticks>(), readValue<N>(k.at("v")),
                   interp == "hold" ? Interp::Hold : interp == "bezier" ? Interp::Bezier : Interp::Linear,
                   e);
    }
  }
  track.finalize();
}

/// Groups nested deeper than this are not loaded (PROJECT_MODEL §4.1): keeps
/// recursion bounded for untrusted documents. Operations refuse to exceed it.
constexpr int kMaxGroupNesting = 32;

Layer readLayer(const json& j, int level = 0) {
  Layer l;
  l.id = j.at("id").get<std::string>();
  const std::string kind = j.at("kind").get<std::string>();
  l.isGroup = kind == "group";
  l.visible = j.at("visible").get<bool>();
  const json& t = j.at("time");
  l.offset = t.at("offset").get<Ticks>();
  l.in = t.at("in").get<Ticks>();
  l.out = t.at("out").get<Ticks>();
  l.parentId = j.value("parentId", "");

  const json& tr = j.at("transform");
  readTrack(tr, "anchor", l.transform.anchor);
  readTrack(tr, "position", l.transform.position);
  readTrack(tr, "scale", l.transform.scale);
  readTrack(tr, "rotation", l.transform.rotation);
  readTrack(tr, "opacity", l.transform.opacity);
  readTrack(tr, "skew", l.transform.skew);
  readTrack(tr, "skewAxis", l.transform.skewAxis);

  if (kind == "text") {
    l.hasColor = true;
    readTrack(j.at("text"), "color", l.color, true);
  } else if (kind == "solid") {
    l.hasColor = true;
    readTrack(j, "color", l.color, true);
  }
  if (l.isGroup && level < kMaxGroupNesting) {
    for (const json& c : j.at("layers")) l.children.push_back(readLayer(c, level + 1));
  }
  return l;
}

}  // namespace

std::vector<Layer> loadMainComposition(const json& project) {
  const std::string mainId = project.at("mainCompositionId").get<std::string>();
  for (const json& c : project.at("compositions")) {
    if (c.at("id").get<std::string>() != mainId) continue;
    std::vector<Layer> layers;
    for (const json& l : c.at("layers")) layers.push_back(readLayer(l));
    return layers;
  }
  throw std::runtime_error("main composition not found");
}

json readJsonFile(const std::string& path) {
  std::ifstream f(path, std::ios::binary);
  if (!f) throw std::runtime_error("cannot open " + path);
  return json::parse(f);
}

}  // namespace evo
