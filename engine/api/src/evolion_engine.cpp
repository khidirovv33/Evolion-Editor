// C API implementation (shared/engine-api/evolion_engine.h, ADR-0005).
// Step 05 scope: engine, projects, transactions, gestures, undo/redo, events;
// step 06 adds evo_project_evaluate. Media, preview and export entry points exist but report "not implemented"
// until step 06; this keeps the ABI complete for binding generators.

#include "evolion_engine.h"

#include <atomic>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <filesystem>
#include <fstream>
#include <memory>
#include <mutex>
#include <random>
#include <string>
#include <vector>

#include "dart_api_dl.h"
#include "evo/load.h"
#include "evo/project.h"
#include "evo/scene.h"

namespace fs = std::filesystem;
using evo::json;

struct evo_engine {
  fs::path cacheDir, projectsDir;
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

  /// Caller holds mu.
  void invalidateEvaluation() {
    evaluator.reset();
    evalLayers.clear();
    evalRevision = -1;
  }
};

namespace {

thread_local std::string gLastError;

/// UTF-8 C string -> path (u8path is deprecated in C++20).
fs::path toPath(const char* utf8) { return fs::path(reinterpret_cast<const char8_t*>(utf8)); }

/// path -> UTF-8 std::string.
std::string toUtf8(const fs::path& p) {
  const std::u8string s = p.u8string();
  return std::string(s.begin(), s.end());
}

evo_status fail(evo_status s, const std::string& message) {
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

char* dupString(const std::string& s) {
  char* p = static_cast<char*>(std::malloc(s.size() + 1));
  if (p) std::memcpy(p, s.c_str(), s.size() + 1);
  return p;
}

void setOut(char** out, const std::string& s) {
  if (out) *out = dupString(s);
}

void emit(evo_engine* engine, evo_event_type type, const json& payload) {
  const std::string text = payload.dump();
  evo_event_callback cb = nullptr;
  void* user = nullptr;
  {
    std::lock_guard<std::mutex> lock(engine->mu);
    cb = engine->callback;
    user = engine->userData;
  }
  if (cb) cb(user, type, text.c_str());
  const int64_t port = engine->dartPort.load();
  if (port != 0 && Dart_PostCObject_DL != nullptr) {
    Dart_CObject typeObj{};
    typeObj.type = Dart_CObject_kInt32;
    typeObj.value.as_int32 = type;
    Dart_CObject textObj{};
    textObj.type = Dart_CObject_kString;
    textObj.value.as_string = const_cast<char*>(text.c_str());
    Dart_CObject* items[] = {&typeObj, &textObj};
    Dart_CObject array{};
    array.type = Dart_CObject_kArray;
    array.value.as_array.length = 2;
    array.value.as_array.values = items;
    Dart_PostCObject_DL(port, &array);
  }
}

void changed(evo_project* p, const std::string& label) {
  emit(p->engine, EVO_EVENT_PROJECT_CHANGED, {{"revision", p->project.revision()}, {"label", label}});
}

/// ULID: 48-bit milliseconds + 80 random bits, Crockford base32.
std::string newUlid() {
  static const char* kAlphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
  static std::mt19937_64 rng{std::random_device{}()};
  static std::mutex m;
  std::lock_guard<std::mutex> lock(m);
  uint64_t ms = uint64_t(std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::system_clock::now().time_since_epoch())
                             .count());
  std::string out(26, '0');
  for (int i = 9; i >= 0; --i) {
    out[i] = kAlphabet[ms & 31];
    ms >>= 5;
  }
  for (int i = 10; i < 26; ++i) out[i] = kAlphabet[rng() & 31];
  return out;
}

std::string isoNow() {
  const std::time_t t = std::time(nullptr);
  std::tm tm{};
#ifdef _WIN32
  gmtime_s(&tm, &t);
#else
  gmtime_r(&t, &tm);
#endif
  char buf[32];
  std::strftime(buf, sizeof buf, "%Y-%m-%dT%H:%M:%SZ", &tm);
  return buf;
}

const json* findById(const json& node, const std::string& id) {
  if (node.is_object()) {
    if (node.contains("id") && node["id"] == id) return &node;
    for (const auto& [key, value] : node.items()) {
      if (key == "keys") continue;  // keyframes are reached through their property
      if (const json* hit = findById(value, id)) return hit;
    }
  } else if (node.is_array()) {
    for (const json& v : node) {
      if (const json* hit = findById(v, id)) return hit;
    }
  }
  return nullptr;
}

evo_status notImplemented(const char* fn) {
  return fail(EVO_ERR_INTERNAL, std::string("not implemented yet: ") + fn + " (roadmap step 06)");
}

}  // namespace

extern "C" {

// ------------------------------------------------------------------ engine

EVO_API uint32_t evo_api_version(void) { return EVO_API_VERSION; }

EVO_API const char* evo_last_error(void) { return gLastError.c_str(); }

EVO_API void evo_free(void* ptr) { std::free(ptr); }

EVO_API evo_status evo_engine_create(const evo_engine_config* config, evo_engine** out_engine) {
  if (!config || !out_engine || !config->projects_dir) return fail(EVO_ERR_INVALID_ARGUMENT, "config and projects_dir are required");
  if (config->struct_size < sizeof(evo_engine_config)) return fail(EVO_ERR_INVALID_ARGUMENT, "unsupported config size");
  return guard([&] {
    auto* e = new evo_engine();
    e->projectsDir = toPath(config->projects_dir);
    if (config->cache_dir) e->cacheDir = toPath(config->cache_dir);
    e->deviceClass = config->device_class;
    e->logLevel = config->log_level;
    fs::create_directories(e->projectsDir);
    *out_engine = e;
    return EVO_OK;
  });
}

EVO_API void evo_engine_destroy(evo_engine* engine) { delete engine; }

EVO_API evo_status evo_set_event_callback(evo_engine* engine, evo_event_callback callback, void* user_data) {
  if (!engine) return fail(EVO_ERR_INVALID_ARGUMENT, "engine is null");
  std::lock_guard<std::mutex> lock(engine->mu);
  engine->callback = callback;
  engine->userData = user_data;
  return EVO_OK;
}

EVO_API intptr_t evo_dart_init_api(void* initialize_api_dl_data) { return Dart_InitializeApiDL(initialize_api_dl_data); }

EVO_API evo_status evo_set_dart_port(evo_engine* engine, int64_t send_port) {
  if (!engine) return fail(EVO_ERR_INVALID_ARGUMENT, "engine is null");
  engine->dartPort = send_port;
  return EVO_OK;
}

// ---------------------------------------------------------------- projects

EVO_API evo_status evo_project_create(evo_engine* engine, const char* settings_json, evo_project** out_project) {
  if (!engine || !out_project) return fail(EVO_ERR_INVALID_ARGUMENT, "engine and out_project are required");
  return guard([&] {
    const json s = settings_json && *settings_json ? json::parse(settings_json) : json::object();
    const int width = s.value("width", 1080), height = s.value("height", 1920);
    if (width < 16 || height < 16 || width > 8192 || height > 8192) throw evo::OpError("width/height out of range");
    json fps = s.value("frameRate", json{{"num", 30}, {"den", 1}});
    const int64_t num = fps.at("num").get<int64_t>(), den = fps.at("den").get<int64_t>();
    if (num <= 0 || den <= 0) throw evo::OpError("invalid frame rate");
    const int64_t duration = s.value("duration", int64_t(10) * EVO_TICKS_PER_SECOND);
    if (duration <= 0) throw evo::OpError("duration must be positive");

    const std::string projectId = newUlid(), compId = newUlid(), now = isoNow();
    json project = {
        {"format", "evolion.project"},
        {"schemaVersion", 1},
        {"id", projectId},
        {"meta", {{"name", s.value("name", std::string("Проект"))}, {"createdAt", now}, {"modifiedAt", now}, {"appVersion", "0.1.0"}}},
        {"settings", {{"colorSpace", "srgb"}, {"audioSampleRate", 48000}, {"previewQuality", "auto"}, {"compositing", s.value("compositing", std::string("gamma"))}}},
        {"assets", json::array()},
        {"compositions",
         {{{"id", compId},
           {"name", "Основная"},
           {"width", width},
           {"height", height},
           {"frameRate", {{"num", num}, {"den", den}}},
           {"duration", duration},
           {"background", s.value("background", json{0, 0, 0, 1})},
           {"layers", json::array()},
           {"markers", json::array()}}}},
        {"mainCompositionId", compId}};

    const fs::path dir = engine->projectsDir / (projectId + ".evproj");
    auto store = evo::ProjectStore::create(dir, std::move(project));
    *out_project = new evo_project(engine, evo::Project(std::move(store)));
    return EVO_OK;
  });
}

EVO_API evo_status evo_project_open(evo_engine* engine, const char* package_path, evo_project** out_project,
                                    char** out_report_json) {
  if (!engine || !package_path || !out_project) return fail(EVO_ERR_INVALID_ARGUMENT, "engine, path and out_project are required");
  return guard([&] {
    const fs::path dir = toPath(package_path);
    if (!fs::exists(dir / "project.json") && !fs::exists(dir / "backups")) {
      return fail(EVO_ERR_NOT_FOUND, "no project package at " + std::string(package_path));
    }
    evo::RecoveryReport rep;
    auto store = evo::ProjectStore::open(dir, &rep);
    if (store.project().value("schemaVersion", 0) > 1) {
      return fail(EVO_ERR_VERSION, "project was saved by a newer version of Evolion");
    }
    *out_project = new evo_project(engine, evo::Project(std::move(store)));
    setOut(out_report_json, json{{"usedBackup", rep.usedBackup},
                                 {"snapshotRevision", rep.snapshotRevision},
                                 {"replayed", rep.replayed},
                                 {"droppedTail", rep.droppedTail}}
                                .dump());
    return EVO_OK;
  });
}

EVO_API void evo_project_close(evo_project* project) {
  if (!project) return;
  guard([&] {
    std::lock_guard<std::mutex> lock(project->mu);
    if (project->project.inGesture()) project->project.endGesture(false);
    project->project.save();
    return EVO_OK;
  });
  delete project;
}

EVO_API evo_status evo_project_save(evo_project* project) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    std::lock_guard<std::mutex> lock(project->mu);
    project->project.save();
    return EVO_OK;
  });
}

EVO_API int64_t evo_project_revision(const evo_project* project) {
  return project ? project->project.revision() : -1;
}

EVO_API evo_status evo_project_get_json(const evo_project* project, const char* object_id, char** out_json) {
  if (!project || !out_json) return fail(EVO_ERR_INVALID_ARGUMENT, "project and out_json are required");
  return guard([&] {
    auto* p = const_cast<evo_project*>(project);
    std::lock_guard<std::mutex> lock(p->mu);
    const json& doc = p->project.document();
    if (!object_id || !*object_id) {
      setOut(out_json, doc.dump());
      return EVO_OK;
    }
    const json* hit = findById(doc, object_id);
    if (!hit) return fail(EVO_ERR_NOT_FOUND, std::string("no object with id ") + object_id);
    setOut(out_json, hit->dump());
    return EVO_OK;
  });
}

EVO_API evo_status evo_project_evaluate(const evo_project* project, evo_ticks t, char** out_json) {
  if (!project || !out_json) return fail(EVO_ERR_INVALID_ARGUMENT, "project and out_json are required");
  return guard([&] {
    auto* p = const_cast<evo_project*>(project);
    std::lock_guard<std::mutex> lock(p->mu);
    if (!p->evaluator || p->evalRevision != p->project.revision()) {
      p->invalidateEvaluation();
      p->evalLayers = evo::loadMainComposition(p->project.document());
      p->evaluator = std::make_unique<evo::Evaluator>(p->evalLayers);
      p->evalRevision = p->project.revision();
    }
    evo::Evaluator& ev = *p->evaluator;
    ev.evaluate(t);

    // Same per-layer format and key order as shared/project-format/vectors.
    using ojson = nlohmann::ordered_json;
    const auto vec2 = [](const std::array<double, 2>& a) { return ojson::array({a[0], a[1]}); };
    ojson layers = ojson::object();
    const auto& nodes = ev.layers();
    const auto& results = ev.results();
    for (size_t i = 0; i < nodes.size(); ++i) {
      const evo::LayerResult& r = results[i];
      const evo::Affine& w = r.world;
      ojson l = {{"active", r.active},
                 {"local", r.local},
                 {"anchor", vec2(r.anchor)},
                 {"position", vec2(r.position)},
                 {"scale", vec2(r.scale)},
                 {"rotation", r.rotation},
                 {"opacity", r.opacity},
                 {"world", ojson::array({w[0], w[1], w[2], w[3], w[4], w[5]})}};
      if (r.hasColor) l["color"] = ojson::array({r.color[0], r.color[1], r.color[2], r.color[3]});
      layers[nodes[i]->id] = std::move(l);
    }
    setOut(out_json, ojson{{"t", t}, {"layers", std::move(layers)}}.dump());
    return EVO_OK;
  });
}

EVO_API evo_status evo_list_projects(evo_engine* engine, char** out_json) {
  if (!engine || !out_json) return fail(EVO_ERR_INVALID_ARGUMENT, "engine and out_json are required");
  return guard([&] {
    json list = json::array();
    for (const auto& entry : fs::directory_iterator(engine->projectsDir)) {
      if (!entry.is_directory() || entry.path().extension() != ".evproj") continue;
      std::error_code ec;
      std::ifstream f(entry.path() / "project.json", std::ios::binary);
      if (!f) continue;
      const json p = json::parse(f, nullptr, false);
      if (p.is_discarded()) continue;  // shown after recovery on open
      json item = {{"path", toUtf8(entry.path())},
                   {"id", p.value("id", "")},
                   {"name", p["meta"].value("name", "")},
                   {"modifiedAt", p["meta"].value("modifiedAt", "")}};
      for (const json& c : p["compositions"]) {
        if (c["id"] == p["mainCompositionId"]) {
          item["width"] = c["width"];
          item["height"] = c["height"];
          item["frameRate"] = c["frameRate"];
          item["duration"] = c["duration"];
        }
      }
      list.push_back(std::move(item));
    }
    setOut(out_json, list.dump());
    return EVO_OK;
  });
}

// ----------------------------------------------------- operations / undo

EVO_API evo_status evo_apply_tx(evo_project* project, const char* tx_json, char** out_inverse_json) {
  if (!project || !tx_json) return fail(EVO_ERR_INVALID_ARGUMENT, "project and tx_json are required");
  return guard([&] {
    const json tx = json::parse(tx_json);
    if (!tx.contains("ops") || !tx["ops"].is_array()) throw evo::OpError("transaction needs an \"ops\" array");
    json inverse;
    {
      std::lock_guard<std::mutex> lock(project->mu);
      project->invalidateEvaluation();
      inverse = project->project.apply(tx);
    }
    setOut(out_inverse_json, inverse.dump());
    changed(project, tx.value("label", ""));
    return EVO_OK;
  });
}

EVO_API evo_status evo_gesture_begin(evo_project* project, const char* label) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    std::lock_guard<std::mutex> lock(project->mu);
    if (project->project.inGesture()) return fail(EVO_ERR_BUSY, "a gesture is already in progress");
    project->project.beginGesture(label ? label : "");
    return EVO_OK;
  });
}

EVO_API evo_status evo_gesture_apply(evo_project* project, const char* op_json) {
  if (!project || !op_json) return fail(EVO_ERR_INVALID_ARGUMENT, "project and op_json are required");
  return guard([&] {
    const json op = json::parse(op_json);
    {
      std::lock_guard<std::mutex> lock(project->mu);
      project->invalidateEvaluation();
      project->project.gestureApply(op);
    }
    emit(project->engine, EVO_EVENT_PROJECT_CHANGED, {{"revision", project->project.revision()}, {"live", true}});
    return EVO_OK;
  });
}

EVO_API evo_status evo_gesture_end(evo_project* project, int32_t commit) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    {
      std::lock_guard<std::mutex> lock(project->mu);
      project->invalidateEvaluation();
      project->project.endGesture(commit != 0);
    }
    changed(project, commit ? "gesture" : "gesture cancelled");
    return EVO_OK;
  });
}

EVO_API int32_t evo_can_undo(const evo_project* project) { return project && project->project.canUndo() ? 1 : 0; }
EVO_API int32_t evo_can_redo(const evo_project* project) { return project && project->project.canRedo() ? 1 : 0; }

EVO_API evo_status evo_undo(evo_project* project, char** out_label) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    std::string label;
    {
      std::lock_guard<std::mutex> lock(project->mu);
      project->invalidateEvaluation();
      label = project->project.undo();
    }
    setOut(out_label, label);
    changed(project, "undo: " + label);
    return EVO_OK;
  });
}

EVO_API evo_status evo_redo(evo_project* project, char** out_label) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    std::string label;
    {
      std::lock_guard<std::mutex> lock(project->mu);
      project->invalidateEvaluation();
      label = project->project.redo();
    }
    setOut(out_label, label);
    changed(project, "redo: " + label);
    return EVO_OK;
  });
}

// ------------------------------------------- media / preview / export (step 06)

EVO_API evo_status evo_media_probe(evo_engine*, const char*, evo_task_id*) { return notImplemented("evo_media_probe"); }
EVO_API evo_status evo_media_import(evo_project*, const char*, evo_task_id*) { return notImplemented("evo_media_import"); }
EVO_API evo_status evo_media_relink(evo_project*, const char*, const char*, int32_t) { return notImplemented("evo_media_relink"); }
EVO_API evo_status evo_thumbnails_request(evo_project*, const char*, evo_ticks, evo_ticks, int32_t, int32_t, evo_task_id*) {
  return notImplemented("evo_thumbnails_request");
}
EVO_API evo_status evo_waveform_request(evo_project*, const char*, evo_ticks, evo_ticks, int32_t, evo_task_id*) {
  return notImplemented("evo_waveform_request");
}
EVO_API evo_status evo_buffer_data(evo_engine*, evo_buffer_id, const uint8_t**, size_t*) { return notImplemented("evo_buffer_data"); }
EVO_API void evo_buffer_release(evo_engine*, evo_buffer_id) {}
EVO_API evo_status evo_preview_set_surface(evo_project*, void*, int32_t, int32_t) { return notImplemented("evo_preview_set_surface"); }
EVO_API evo_status evo_preview_set_quality(evo_project*, evo_preview_quality) { return notImplemented("evo_preview_set_quality"); }
EVO_API evo_status evo_preview_set_composition(evo_project*, const char*) { return notImplemented("evo_preview_set_composition"); }
EVO_API evo_status evo_preview_set_selection(evo_project*, const char*) { return notImplemented("evo_preview_set_selection"); }
EVO_API evo_status evo_preview_hit_test(evo_project*, float, float, char**) { return notImplemented("evo_preview_hit_test"); }
EVO_API evo_status evo_play(evo_project*) { return notImplemented("evo_play"); }
EVO_API evo_status evo_pause(evo_project*) { return notImplemented("evo_pause"); }
EVO_API evo_status evo_seek(evo_project*, evo_ticks, int32_t) { return notImplemented("evo_seek"); }
EVO_API evo_ticks evo_playhead(const evo_project*) { return 0; }
EVO_API evo_status evo_export_start(evo_project*, const char*, const char*, evo_task_id*) { return notImplemented("evo_export_start"); }
EVO_API evo_status evo_export_estimate(evo_project*, const char*, char**) { return notImplemented("evo_export_estimate"); }
EVO_API evo_status evo_task_cancel(evo_engine*, evo_task_id) { return notImplemented("evo_task_cancel"); }

}  // extern "C"
