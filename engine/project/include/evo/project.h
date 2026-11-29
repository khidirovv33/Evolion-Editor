// Project = persistent store + undo/redo + gestures (ARCHITECTURE.md §5.1).
#pragma once

#include <optional>
#include <string>
#include <vector>

#include "evo/store.h"

namespace evo {

/// Undo/redo are ordinary transactions: undo applies (and journals) the
/// inverse, so recovery after a crash reproduces exactly what the user saw.
class Project {
 public:
  static constexpr size_t kUndoLimit = 200;

  explicit Project(ProjectStore store) : store_(std::move(store)) {}

  /// Applies {"label","ops"} atomically; clears redo. Returns the inverse.
  json apply(const json& tx);

  bool canUndo() const { return !undo_.empty() && !gesture_; }
  bool canRedo() const { return !redo_.empty() && !gesture_; }
  /// Returns the label of the undone / redone transaction.
  std::string undo();
  std::string redo();

  /// Gesture: live ops (dragging) become one undo step and one journal entry.
  void beginGesture(const std::string& label);
  void gestureApply(const json& op);
  void endGesture(bool commit);
  bool inGesture() const { return gesture_.has_value(); }

  void save() { store_.snapshot(); }
  const json& document() const { return store_.project(); }
  int64_t revision() const { return store_.revision(); }
  const std::filesystem::path& dir() const { return store_.dir(); }

 private:
  struct Step {
    std::string label;
    json tx;       // as applied
    json inverse;  // undoes tx
  };
  struct Gesture {
    std::string label;
    json ops = json::array();
    std::vector<json> inverses;
  };

  void push(std::vector<Step>& stack, Step step);

  ProjectStore store_;
  std::vector<Step> undo_, redo_;
  std::optional<Gesture> gesture_;
};

}  // namespace evo
