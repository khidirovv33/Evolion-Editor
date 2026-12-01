// Composition evaluation (PROJECT_MODEL.md §6, ADR-0003). Origin: spike SP-3.
#pragma once

#include <array>
#include <string>
#include <vector>

#include "evo/anim.h"

namespace evo {

/// 2D affine [a, b, c, d, e, f]: x' = a·x + c·y + e, y' = b·x + d·y + f.
using Affine = std::array<double, 6>;
inline constexpr Affine kIdentity{1, 0, 0, 1, 0, 0};
Affine mul(const Affine& m, const Affine& n);

struct Transform {
  Vec2 anchor, position, scale;
  Scalar rotation, opacity, skew, skewAxis;
};

/// One layer node. Groups own their children (hierarchical time).
struct Layer {
  std::string id;
  bool isGroup = false;
  bool visible = true;
  Ticks offset = 0, in = 0, out = 1;
  std::string parentId;  // parenting (transform only), sibling id or empty
  Transform transform;
  bool hasColor = false;  // text or solid layers
  Color color;
  std::vector<Layer> children;
};

struct LayerResult {
  bool active = false;
  Ticks local = 0;
  std::array<double, 2> anchor{}, position{}, scale{};
  double rotation = 0, opacity = 0;
  Affine world = kIdentity;
  bool hasColor = false;
  std::array<double, 4> color{};
};

/// Flattens a layer tree once; evaluate() then runs without allocations.
class Evaluator {
 public:
  explicit Evaluator(const std::vector<Layer>& layers);

  /// Evaluates every layer at composition time T into results().
  void evaluate(Ticks T);

  const std::vector<LayerResult>& results() const { return results_; }
  const std::vector<const Layer*>& layers() const { return nodes_; }

 private:
  struct Node {
    const Layer* layer;
    int group;   // index of the enclosing group node, -1 at composition level
    int parent;  // index of the parenting sibling node, -1 if none
  };
  void flatten(const std::vector<Layer>& layers, int group);

  std::vector<const Layer*> nodes_;
  std::vector<Node> info_;
  std::vector<int> order_;  // dependency order: group and parent first
  std::vector<LayerResult> results_;
};

}  // namespace evo
