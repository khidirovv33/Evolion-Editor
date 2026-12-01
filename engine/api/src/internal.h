// Internal structures of the C API, shared by evolion_engine.cpp,
// render_api.cpp and preview_api.cpp. Not part of the public ABI.
#pragma once

#include "evolion_engine.h"

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <vector>

#include "evo/project.h"
#include "evo/render.h"
#include "evo/scene.h"

namespace fs = std::filesystem;
using evo::json;

struct evo_preview;  // defined in preview_api.cpp

/// preview_api.cpp: called by evo_project_close before the project is freed,
/// with no lock held. Unregisters the project from the JNI liveness set while
/// the preview is still intact, so a late Kotlin callback can't reach it.
void evoPreviewProjectClosing(evo_project* project);

struct evo_engine {
  fs::path cacheDir, projectsDir;
  evo::render::FontRegistry fonts;  // evo_engine_register_font (ADR-0008)
  int32_t deviceClass = 0, logLevel = 0;
  std::mutex mu;  // guards callbacks
  evo_event_callback callback = nullptr;
  void* userData = nullptr;
  std::atomic<int64_t> dartPort{0};
};

struct evo_project {
  evo_project(evo_engine* e, evo::Project p) : engine(e), project(std::move(p)) {}

  evo_engine* engine;
  std::mutex mu;  // until the model thread lands (ADR-0006), calls are serialized here
  evo::Project project;

  // Cache for evo_project_evaluate. The Evaluator points into evalLayers and
  // keeps per-track hints, so both must never outlive the document they were
  // built from: every mutating call drops them (gesture ops change the
  // document without changing the revision); the revision is a second guard.
  std::vector<evo::Layer> evalLayers;
  std::unique_ptr<evo::Evaluator> evaluator;
  int64_t evalRevision = -1;

  /// Set by evo_project_close (under mu): no new preview after this.
  bool closing = false;

  /// Bumped on every document change, including live gesture ops.
  std::atomic<uint64_t> version{0};

  /// Set by the preview (preview_api.cpp) to wake its render thread. Called
  /// with mu held: it must not lock mu.
  std::function<void()> previewWake;

  /// Every mutating entry point calls this. Caller holds mu.
  void contentChanged() {
    invalidateEvaluation();
    version.fetch_add(1);
    if (previewWake) previewWake();
  }

  /// Caller holds mu.
  void invalidateEvaluation() {
    evaluator.reset();
    evalLayers.clear();
    evalRevision = -1;
  }

  /// Preview state (preview_api.cpp). Declared last so it is destroyed first:
  /// its thread reads the members above.
  std::shared_ptr<evo_preview> preview;
};

namespace evo_api {

inline thread_local std::string gLastError;

/// UTF-8 C string -> path (u8path is deprecated in C++20).
inline fs::path toPath(const char* utf8) { return fs::path(reinterpret_cast<const char8_t*>(utf8)); }

/// path -> UTF-8 std::string.
inline std::string toUtf8(const fs::path& p) {
  const std::u8string s = p.u8string();
  return std::string(s.begin(), s.end());
}

inline evo_status fail(evo_status s, const std::string& message) {
  gLastError = message;
  return s;
}

/// Runs `body`, translating exceptions into status codes (none cross the ABI).
template <typename F>
evo_status guard(F&& body) {
  try {
    gLastError.clear();
    return body();
  } catch (const evo::BusyError& e) {
    return fail(EVO_ERR_BUSY, e.what());
  } catch (const evo::OpError& e) {
    return fail(EVO_ERR_INVALID_OPERATION, e.what());
  } catch (const json::parse_error& e) {
    return fail(EVO_ERR_INVALID_ARGUMENT, std::string("invalid JSON: ") + e.what());
  } catch (const json::exception& e) {
    return fail(EVO_ERR_INVALID_ARGUMENT, e.what());
  } catch (const fs::filesystem_error& e) {
    return fail(EVO_ERR_IO, e.what());
  } catch (const std::exception& e) {
    return fail(EVO_ERR_INTERNAL, e.what());
  } catch (...) {
    return fail(EVO_ERR_INTERNAL, "unknown error");
  }
}

inline char* dupString(const std::string& s) {
  char* p = static_cast<char*>(std::malloc(s.size() + 1));
  if (p) std::memcpy(p, s.c_str(), s.size() + 1);
  return p;
}

inline void setOut(char** out, const std::string& s) {
  if (out) *out = dupString(s);
}

/// Render settings from untrusted document content (never throws).
inline evo::render::Settings renderSettingsOf(const json& doc) {
  evo::render::Settings s;
  if (doc.is_object()) {
    const auto it = doc.find("settings");
    if (it != doc.end() && it->is_object()) {
      const auto c = it->find("compositing");
      s.linear = c != it->end() && c->is_string() && c->get<std::string>() == "linear";
    }
  }
  return s;
}

inline evo_status notImplemented(const char* fn) {
  return fail(EVO_ERR_INTERNAL, std::string("not implemented yet: ") + fn + " (roadmap step 06)");
}

}  // namespace evo_api
