#include "evo/store.h"

#include <algorithm>
#include <fstream>
#include <sstream>
#include <vector>

#ifdef _WIN32
#include <io.h>
#else
#include <fcntl.h>
#include <unistd.h>
#endif

namespace evo {

namespace fs = std::filesystem;

namespace {

void syncFile(std::FILE* f) {
  std::fflush(f);
#ifdef _WIN32
  _commit(_fileno(f));
#else
  fsync(fileno(f));
#endif
}

void syncDir([[maybe_unused]] const fs::path& dir) {
#ifndef _WIN32
  // Makes the rename itself durable on POSIX file systems.
  const int fd = ::open(dir.c_str(), O_RDONLY);
  if (fd >= 0) {
    fsync(fd);
    ::close(fd);
  }
#endif
}

bool readFile(const fs::path& p, std::string& out) {
  std::ifstream f(p, std::ios::binary);
  if (!f) return false;
  std::ostringstream ss;
  ss << f.rdbuf();
  out = ss.str();
  return true;
}

bool parseProject(const fs::path& p, json& out) {
  std::string data;
  if (!readFile(p, data)) return false;
  out = json::parse(data, nullptr, /*allow_exceptions=*/false);
  return !out.is_discarded() && out.is_object() && out.value("format", "") == "evolion.project";
}

int64_t revisionOf(const json& project) { return project["meta"].value("revision", int64_t(0)); }

}  // namespace

void writeFileAtomic(const fs::path& target, const std::string& data) {
  const fs::path tmp = fs::path(target).concat(".tmp");
  std::FILE* f = std::fopen(tmp.string().c_str(), "wb");
  if (!f) throw std::runtime_error("cannot write " + tmp.string());
  const bool ok = std::fwrite(data.data(), 1, data.size(), f) == data.size();
  syncFile(f);
  std::fclose(f);
  if (!ok) throw std::runtime_error("short write " + tmp.string());
  fs::rename(tmp, target);  // atomic replace (MoveFileEx REPLACE_EXISTING / rename(2))
  syncDir(target.parent_path());
}

ProjectStore::ProjectStore(fs::path dir, json project, int64_t revision)
    : dir_(std::move(dir)), project_(std::move(project)), revision_(revision) {}

ProjectStore::ProjectStore(ProjectStore&& o) noexcept
    : durable(o.durable), dir_(std::move(o.dir_)), project_(std::move(o.project_)), revision_(o.revision_),
      journal_(o.journal_) {
  o.journal_ = nullptr;
}

ProjectStore::~ProjectStore() {
  if (journal_) std::fclose(journal_);
}

void ProjectStore::openJournal() {
  if (journal_) std::fclose(journal_);
  journal_ = std::fopen((dir_ / "journal.log").string().c_str(), "ab");
  if (!journal_) throw std::runtime_error("cannot open journal");
}

ProjectStore ProjectStore::create(const fs::path& dir, json project) {
  fs::create_directories(dir / "backups");
  project["meta"]["revision"] = 0;
  writeFileAtomic(dir / "project.json", project.dump());
  std::FILE* j = std::fopen((dir / "journal.log").string().c_str(), "wb");
  if (j) std::fclose(j);
  ProjectStore s(dir, std::move(project), 0);
  s.openJournal();
  return s;
}

ProjectStore ProjectStore::open(const fs::path& dir, RecoveryReport* report) {
  RecoveryReport rep;
  json project;
  if (!parseProject(dir / "project.json", project)) {
    // Newest readable backup.
    std::vector<fs::path> backups;
    if (fs::exists(dir / "backups")) {
      for (const auto& e : fs::directory_iterator(dir / "backups")) backups.push_back(e.path());
    }
    std::sort(backups.begin(), backups.end(), [](const fs::path& a, const fs::path& b) {
      return fs::last_write_time(a) > fs::last_write_time(b);
    });
    bool found = false;
    for (const auto& b : backups) {
      if (parseProject(b, project)) {
        found = true;
        break;
      }
    }
    if (!found) throw std::runtime_error("no readable snapshot in " + dir.string());
    rep.usedBackup = true;
  }
  int64_t revision = revisionOf(project);
  rep.snapshotRevision = revision;

  std::ifstream journal(dir / "journal.log", std::ios::binary);
  std::string line;
  while (std::getline(journal, line)) {
    if (line.empty()) continue;
    const json entry = json::parse(line, nullptr, false);
    if (entry.is_discarded() || !entry.contains("seq") || !entry.contains("tx")) {
      rep.droppedTail = true;  // torn write at the end of the journal
      break;
    }
    const int64_t seq = entry["seq"].get<int64_t>();
    if (seq <= revision) {
      ++rep.skipped;
      continue;
    }
    if (seq != revision + 1) {
      rep.droppedTail = true;  // gap: nothing after it can be trusted
      break;
    }
    try {
      applyTx(project, entry["tx"]);
    } catch (const std::exception&) {
      rep.droppedTail = true;
      break;
    }
    revision = seq;
    ++rep.replayed;
  }
  journal.close();

  ProjectStore s(dir, std::move(project), revision);
  if (rep.replayed > 0 || rep.droppedTail || rep.usedBackup || rep.skipped > 0) {
    s.snapshot();  // fold the journal into a clean snapshot
  } else {
    s.openJournal();
  }
  if (report) *report = rep;
  return s;
}

json ProjectStore::apply(const json& tx) {
  json inverse = applyTx(project_, tx);  // throws without side effects
  const json entry = {{"seq", revision_ + 1}, {"tx", tx}};
  const std::string line = entry.dump() + "\n";
  if (std::fwrite(line.data(), 1, line.size(), journal_) != line.size()) {
    applyTx(project_, inverse);
    throw std::runtime_error("journal write failed");
  }
  if (durable) {
    syncFile(journal_);
  } else {
    std::fflush(journal_);
  }
  ++revision_;
  return inverse;
}

json ProjectStore::applyLive(const json& op) { return applyOp(project_, op); }

void ProjectStore::journalApplied(const json& tx) {
  const json entry = {{"seq", revision_ + 1}, {"tx", tx}};
  const std::string line = entry.dump() + "\n";
  if (std::fwrite(line.data(), 1, line.size(), journal_) != line.size()) {
    throw std::runtime_error("journal write failed");
  }
  if (durable) {
    syncFile(journal_);
  } else {
    std::fflush(journal_);
  }
  ++revision_;
}

void ProjectStore::snapshot() {
  project_["meta"]["revision"] = revision_;
  const fs::path current = dir_ / "project.json";
  fs::create_directories(dir_ / "backups");
  if (fs::exists(current)) {
    json old;
    if (parseProject(current, old)) {
      const fs::path backup = dir_ / "backups" / ("project." + std::to_string(revisionOf(old)) + ".json");
      std::error_code ec;
      fs::copy_file(current, backup, fs::copy_options::overwrite_existing, ec);
    }
  }
  writeFileAtomic(current, project_.dump());

  // Start an empty journal. If we crash before this, replay skips seq <= revision.
  if (journal_) std::fclose(journal_);
  journal_ = std::fopen((dir_ / "journal.log").string().c_str(), "wb");
  if (!journal_) throw std::runtime_error("cannot reset journal");
  syncFile(journal_);

  // Keep the newest kMaxBackups backups.
  std::vector<fs::path> backups;
  for (const auto& e : fs::directory_iterator(dir_ / "backups")) backups.push_back(e.path());
  if (int(backups.size()) > kMaxBackups) {
    std::sort(backups.begin(), backups.end(), [](const fs::path& a, const fs::path& b) {
      return fs::last_write_time(a) > fs::last_write_time(b);
    });
    for (size_t i = kMaxBackups; i < backups.size(); ++i) fs::remove(backups[i]);
  }
}

}  // namespace evo
