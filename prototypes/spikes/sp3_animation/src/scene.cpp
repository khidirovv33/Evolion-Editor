#include "evo/scene.h"

#include <cmath>
#include <stdexcept>
#include <unordered_map>

namespace evo {

Affine mul(const Affine& m, const Affine& n) {
  return {
      m[0] * n[0] + m[2] * n[1],
      m[1] * n[0] + m[3] * n[1],
      m[0] * n[2] + m[2] * n[3],
      m[1] * n[2] + m[3] * n[3],
      m[0] * n[4] + m[2] * n[5] + m[4],
      m[1] * n[4] + m[3] * n[5] + m[5],
  };
}

namespace {

constexpr double kDeg = 3.14159265358979323846 / 180.0;

Affine rotation(double deg) {
  const double c = std::cos(deg * kDeg), s = std::sin(deg * kDeg);
  return {c, s, -s, c, 0, 0};
}

/// T(position) · R(rotation) · Skew · S(scale) · T(−anchor).
Affine localMatrix(const LayerResult& r, double skew, double skewAxis) {
  Affine m{1, 0, 0, 1, r.position[0], r.position[1]};
  m = mul(m, rotation(r.rotation));
  if (skew != 0) {
    m = mul(m, rotation(skewAxis));
    m = mul(m, Affine{1, 0, -std::tan(skew * kDeg), 1, 0, 0});
    m = mul(m, rotation(-skewAxis));
  }
  m = mul(m, Affine{r.scale[0], 0, 0, r.scale[1], 0, 0});
  m = mul(m, Affine{1, 0, 0, 1, -r.anchor[0], -r.anchor[1]});
  return m;
}

}  // namespace

Evaluator::Evaluator(const std::vector<Layer>& layers) {
  flatten(layers, -1);
  results_.resize(nodes_.size());

  // Topological order so a node's group and parent are evaluated first.
  std::vector<int> state(nodes_.size(), 0);  // 0 new, 1 visiting, 2 done
  order_.reserve(nodes_.size());
  auto visit = [&](auto&& self, int i) -> void {
    if (state[i] == 2) return;
    if (state[i] == 1) throw std::runtime_error("parenting cycle");
    state[i] = 1;
    if (info_[i].group >= 0) self(self, info_[i].group);
    if (info_[i].parent >= 0) self(self, info_[i].parent);
    state[i] = 2;
    order_.push_back(i);
  };
  for (int i = 0; i < int(nodes_.size()); ++i) visit(visit, i);
}

void Evaluator::flatten(const std::vector<Layer>& layers, int group) {
  const int first = int(nodes_.size());
  std::unordered_map<std::string, int> byId;
  for (const Layer& l : layers) {
    byId[l.id] = int(nodes_.size());
    nodes_.push_back(&l);
    info_.push_back({&l, group, -1});
  }
  for (int i = first; i < first + int(layers.size()); ++i) {
    const Layer& l = *nodes_[i];
    if (!l.parentId.empty()) {
      const auto it = byId.find(l.parentId);
      if (it == byId.end()) throw std::runtime_error("unknown parentId " + l.parentId);
      info_[i].parent = it->second;
    }
  }
  for (int i = first; i < first + int(layers.size()); ++i) {
    if (nodes_[i]->isGroup) flatten(nodes_[i]->children, i);
  }
}

void Evaluator::evaluate(Ticks T) {
  for (const int i : order_) {
    const Node& n = info_[i];
    const Layer& l = *n.layer;
    LayerResult& r = results_[i];

    const Ticks parentTime = n.group < 0 ? T : results_[n.group].local;
    const bool groupActive = n.group < 0 || results_[n.group].active;
    r.local = parentTime - l.offset;
    r.active = groupActive && l.visible && r.local >= l.in && r.local < l.out;

    const Transform& tr = l.transform;
    r.anchor = tr.anchor.eval(r.local);
    r.position = tr.position.eval(r.local);
    r.scale = tr.scale.eval(r.local);
    r.rotation = tr.rotation.eval(r.local)[0];
    r.opacity = tr.opacity.eval(r.local)[0];
    const double skew = tr.skew.eval(r.local)[0];
    const double skewAxis = tr.skewAxis.eval(r.local)[0];

    const Affine& base = n.parent >= 0 ? results_[n.parent].world
                         : n.group >= 0 ? results_[n.group].world
                                        : kIdentity;
    r.world = mul(base, localMatrix(r, skew, skewAxis));

    r.hasColor = l.hasColor;
    if (l.hasColor) r.color = l.color.eval(r.local);
  }
}

}  // namespace evo
