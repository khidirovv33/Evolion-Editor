#include "evo/project.h"

#include <algorithm>

namespace evo {

void Project::push(std::vector<Step>& stack, Step step) {
  stack.push_back(std::move(step));
  if (stack.size() > kUndoLimit) stack.erase(stack.begin());
}

json Project::apply(const json& tx) {
  if (gesture_) throw OpError("a gesture is in progress");
  json inverse = store_.apply(tx);
  inverse["label"] = tx.value("label", "");
  push(undo_, {tx.value("label", ""), tx, inverse});
  redo_.clear();
  return inverse;
}

std::string Project::undo() {
  if (!canUndo()) throw OpError("nothing to undo");
  // Apply first: if it is rejected the step stays on the stack.
  store_.apply(undo_.back().inverse);
  Step step = std::move(undo_.back());
  undo_.pop_back();
  const std::string label = step.label;
  push(redo_, std::move(step));
  return label;
}

std::string Project::redo() {
  if (!canRedo()) throw OpError("nothing to redo");
  json inverse = store_.apply(redo_.back().tx);
  Step step = std::move(redo_.back());
  redo_.pop_back();
  step.inverse = std::move(inverse);
  step.inverse["label"] = step.label;
  const std::string label = step.label;
  push(undo_, std::move(step));
  return label;
}

void Project::beginGesture(const std::string& label) {
  if (gesture_) throw BusyError("a gesture is already in progress");
  gesture_ = Gesture{label, json::array(), {}};
}

void Project::gestureApply(const json& op) {
  if (!gesture_) throw OpError("no gesture in progress");
  gesture_->inverses.push_back(store_.applyLive(op));
  gesture_->ops.push_back(op);
}

void Project::endGesture(bool commit) {
  if (!gesture_) throw OpError("no gesture in progress");
  Gesture g = std::move(*gesture_);
  gesture_.reset();
  if (g.ops.empty()) return;
  json inverseOps = json::array();
  for (auto it = g.inverses.rbegin(); it != g.inverses.rend(); ++it) inverseOps.push_back(*it);
  if (!commit) {
    for (const json& op : inverseOps) store_.applyLive(op);
    return;
  }
  const json tx = {{"label", g.label}, {"ops", g.ops}};
  try {
    store_.journalApplied(tx);
  } catch (...) {
    for (const json& op : inverseOps) store_.applyLive(op);
    throw;
  }
  push(undo_, {g.label, tx, {{"label", g.label}, {"ops", inverseOps}}});
  redo_.clear();
}

}  // namespace evo
