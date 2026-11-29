// Project package persistence (PROJECT_MODEL.md §8). Origin: spike SP-7.
//
//   <dir>/project.json   snapshot, meta.revision = last applied transaction
//   <dir>/journal.log    transactions after the snapshot, JSON Lines
//   <dir>/backups/       previous snapshots, last kMaxBackups kept
#pragma once

#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <string>

#include "evo/ops.h"

namespace evo {

struct RecoveryReport {
  bool usedBackup = false;     // project.json was unreadable
  int64_t snapshotRevision = 0;
  int replayed = 0;            // journal transactions applied
  int skipped = 0;             // journal entries already in the snapshot
  bool droppedTail = false;    // an incomplete / corrupt last line was ignored
};

class ProjectStore {
 public:
  static constexpr int kMaxBackups = 10;

  /// Creates a new package with `project` as the first snapshot.
  static ProjectStore create(const std::filesystem::path& dir, json project);

  /// Opens a package: snapshot (or newest valid backup) + journal replay.
  static ProjectStore open(const std::filesystem::path& dir, RecoveryReport* report = nullptr);

  ProjectStore(ProjectStore&&) noexcept;
  ProjectStore& operator=(ProjectStore&&) = delete;
  ~ProjectStore();

  /// Applies a transaction, appends it to the journal and makes it durable
  /// (flush + fsync) before returning. Returns the inverse transaction.
  json apply(const json& tx);

  /// Live edits during a gesture: applied to the model only, not journaled.
  /// Returns the inverse op. Finish with journalApplied() or roll back.
  json applyLive(const json& op);

  /// Journals a transaction whose ops were already applied with applyLive().
  void journalApplied(const json& tx);

  /// Writes a new snapshot atomically and starts an empty journal.
  void snapshot();

  const json& project() const { return project_; }
  int64_t revision() const { return revision_; }
  const std::filesystem::path& dir() const { return dir_; }

  /// When false, apply() skips fsync (measures its cost; never in production).
  bool durable = true;

 private:
  ProjectStore(std::filesystem::path dir, json project, int64_t revision);
  void openJournal();

  std::filesystem::path dir_;
  json project_;
  int64_t revision_ = 0;
  std::FILE* journal_ = nullptr;
};

/// Writes a file atomically: temp file -> fsync -> rename over the target.
void writeFileAtomic(const std::filesystem::path& target, const std::string& data);

}  // namespace evo
