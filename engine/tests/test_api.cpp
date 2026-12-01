// C API end to end: the same calls Flutter makes through engine_bridge.
#include <algorithm>
#include <cmath>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

#include "check.h"
#include "evolion_engine.h"
#include "nlohmann/json.hpp"

namespace fs = std::filesystem;
using nlohmann::json;

namespace {

struct Events {
  std::vector<std::pair<int, std::string>> list;
  static void cb(void* user, int32_t type, const char* text) {
    static_cast<Events*>(user)->list.emplace_back(type, text);
  }
};

std::string take(char* s) {
  std::string out = s ? s : "";
  evo_free(s);
  return out;
}

evo_engine* makeEngine(const char* sub) {
  const std::string dir = (check::workDir() / sub).string();
  evo_engine_config cfg{};
  cfg.struct_size = sizeof cfg;
  cfg.projects_dir = dir.c_str();
  evo_engine* e = nullptr;
  CHECK(evo_engine_create(&cfg, &e) == EVO_OK);
  return e;
}

const char* kAddLayer = R"({"label":"добавление текста","ops":[{"op":"layer.add","compositionId":"%s","index":0,
  "layer":{"id":"01JH0000000000000000000001","kind":"text","name":"Заголовок","visible":true,"locked":false,
  "time":{"offset":0,"in":0,"out":2116800000},
  "transform":{"anchor":{"value":[0,0]},"position":{"value":[540,960]},"scale":{"value":[1,1]},
               "rotation":{"value":0},"opacity":{"value":1}},
  "text":{"content":{"value":"EVOLION"},"font":{"family":"Inter","weight":700,"italic":false},
          "size":{"value":120},"color":{"value":[1,1,1,1]},"align":"center"}}}]})";

json evaluate(const evo_project* p, evo_ticks t) {
  char* out = nullptr;
  const evo_status s = evo_project_evaluate(p, t, &out);
  CHECK(s == EVO_OK);
  if (s != EVO_OK) {
    std::printf("    evaluate failed: %s\n", evo_last_error());
    return json::object();
  }
  return json::parse(take(out));
}

bool closeNum(const json& got, const json& want) {
  if (!got.is_number() || !want.is_number()) return false;
  const double g = got.get<double>(), w = want.get<double>();
  return std::abs(g - w) <= 1e-6 * std::max(1.0, std::abs(w));
}

bool closeArr(const json& got, const json& want) {
  if (!got.is_array() || got.size() != want.size()) return false;
  for (size_t i = 0; i < want.size(); ++i) {
    if (!closeNum(got[i], want[i])) return false;
  }
  return true;
}

/// Compares one evaluated layer with a reference-vector layer.
bool sameLayer(const json& got, const json& want) {
  if (!got.is_object()) return false;
  bool ok = got.at("active") == want.at("active") && got.at("local") == want.at("local");
  for (const char* k : {"anchor", "position", "scale", "world"}) ok = ok && closeArr(got.at(k), want.at(k));
  for (const char* k : {"rotation", "opacity"}) ok = ok && closeNum(got.at(k), want.at(k));
  ok = ok && got.contains("color") == want.contains("color");
  if (want.contains("color")) ok = ok && closeArr(got.at("color"), want.at("color"));
  return ok;
}

}  // namespace

TEST("api: version, engine, empty project list") {
  CHECK(evo_api_version() == EVO_API_VERSION);
  evo_engine* e = makeEngine("api-empty");
  char* list = nullptr;
  CHECK(evo_list_projects(e, &list) == EVO_OK);
  CHECK(take(list) == "[]");
  evo_engine_destroy(e);
}

TEST("api: create, edit, undo/redo, gesture, events, reopen") {
  evo_engine* e = makeEngine("api-flow");
  Events events;
  evo_set_event_callback(e, &Events::cb, &events);

  evo_project* p = nullptr;
  CHECK(evo_project_create(e, R"({"name":"Тест","width":1080,"height":1920,"frameRate":{"num":30,"den":1}})", &p) ==
        EVO_OK);
  char* raw = nullptr;
  CHECK(evo_project_get_json(p, nullptr, &raw) == EVO_OK);
  const json doc = json::parse(take(raw));
  CHECK(doc["meta"]["name"] == "Тест");
  CHECK(doc["settings"]["compositing"] == "gamma");
  const std::string compId = doc["mainCompositionId"];

  std::vector<char> tx(4096);
  std::snprintf(tx.data(), tx.size(), kAddLayer, compId.c_str());
  char* inverse = nullptr;
  CHECK(evo_apply_tx(p, tx.data(), &inverse) == EVO_OK);
  CHECK(json::parse(take(inverse))["ops"][0]["op"] == "layer.remove");
  CHECK(evo_project_revision(p) == 1);
  CHECK(!events.list.empty() && events.list.back().first == EVO_EVENT_PROJECT_CHANGED);

  CHECK(evo_project_get_json(p, "01JH0000000000000000000001", &raw) == EVO_OK);
  CHECK(json::parse(take(raw))["name"] == "Заголовок");

  // Invalid operation: rejected, project unchanged, readable error.
  CHECK(evo_apply_tx(p, R"({"label":"x","ops":[{"op":"layer.trim","layerId":"01JH0000000000000000000001","in":5,"out":1}]})",
                     nullptr) == EVO_ERR_INVALID_OPERATION);
  CHECK(std::strstr(evo_last_error(), "in must be < out") != nullptr);
  CHECK(evo_apply_tx(p, "{not json", nullptr) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_project_revision(p) == 1);

  // Gesture.
  CHECK(evo_gesture_begin(p, "перемещение") == EVO_OK);
  CHECK(evo_gesture_begin(p, "второй") == EVO_ERR_BUSY);
  for (int i = 0; i < 10; ++i) {
    const std::string op = R"({"op":"prop.set","layerId":"01JH0000000000000000000001","prop":"transform.position","value":[)" +
                           std::to_string(540 + i) + ",960]}";
    CHECK(evo_gesture_apply(p, op.c_str()) == EVO_OK);
  }
  CHECK(evo_gesture_end(p, 1) == EVO_OK);
  CHECK(evo_project_revision(p) == 2);

  char* label = nullptr;
  CHECK(evo_can_undo(p) == 1);
  CHECK(evo_undo(p, &label) == EVO_OK);
  CHECK(take(label) == "перемещение");
  CHECK(evo_redo(p, &label) == EVO_OK);
  CHECK(take(label) == "перемещение");

  // Not-yet-implemented entry points report it instead of crashing.
  CHECK(evo_play(p) == EVO_ERR_INTERNAL);
  CHECK(std::strstr(evo_last_error(), "step 06") != nullptr);

  evo_project_close(p);

  char* list = nullptr;
  CHECK(evo_list_projects(e, &list) == EVO_OK);
  const json projects = json::parse(take(list));
  CHECK(projects.size() == 1);
  CHECK(projects[0]["name"] == "Тест");

  evo_project* reopened = nullptr;
  char* report = nullptr;
  const std::string path = projects[0]["path"];
  CHECK(evo_project_open(e, path.c_str(), &reopened, &report) == EVO_OK);
  take(report);
  CHECK(evo_project_get_json(reopened, "01JH0000000000000000000001", &raw) == EVO_OK);
  CHECK(json::parse(take(raw))["transform"]["position"]["value"][0] == 549);
  evo_project_close(reopened);

  CHECK(evo_project_open(e, (check::workDir() / "nope").string().c_str(), &reopened, nullptr) == EVO_ERR_NOT_FOUND);
  evo_engine_destroy(e);
}

TEST("api: evaluate matches the reference vectors (every sample, forwards and backwards)") {
  evo_engine* e = makeEngine("api-eval-vectors");
  int files = 0;
  long checks = 0;
  for (const auto& entry : fs::directory_iterator(EVO_VECTORS_DIR)) {
    if (entry.path().extension() != ".json") continue;
    std::ifstream in(entry.path(), std::ios::binary);
    const json doc = json::parse(in);
    json project = doc.at("project");
    project["meta"]["revision"] = 0;

    const fs::path dir = check::workDir() / ("vec-" + std::to_string(files) + ".evproj");
    fs::create_directories(dir);
    {
      std::ofstream out(dir / "project.json", std::ios::binary);
      out << project.dump();
    }
    evo_project* p = nullptr;
    CHECK(evo_project_open(e, dir.string().c_str(), &p, nullptr) == EVO_OK);
    if (!p) continue;

    const json& samples = doc.at("samples");
    std::vector<size_t> order(samples.size());
    for (size_t i = 0; i < order.size(); ++i) order[i] = i;
    // Forwards (playback: warm hints) then backwards (scrubbing): same results.
    for (int pass = 0; pass < 2; ++pass) {
      if (pass == 1) std::reverse(order.begin(), order.end());
      for (const size_t i : order) {
        const json& s = samples[i];
        const evo_ticks t = s.at("t").get<evo_ticks>();
        const json got = evaluate(p, t);
        CHECK(got.value("t", evo_ticks(-1)) == t);
        const json& layers = got.at("layers");
        CHECK(layers.size() == s.at("layers").size());
        for (const auto& [id, want] : s.at("layers").items()) {
          const bool ok = layers.contains(id) && sameLayer(layers.at(id), want);
          CHECK(ok);
          if (!ok) {
            std::printf("    %s t=%lld layer %s\n", entry.path().filename().string().c_str(), static_cast<long long>(t),
                        id.c_str());
          }
          ++checks;
        }
      }
    }
    evo_project_close(p);
    ++files;
  }
  CHECK(files >= 9);
  CHECK(checks > 2000);
  evo_engine_destroy(e);
}

TEST("api: evaluate reflects edits, gestures, undo and redo") {
  evo_engine* e = makeEngine("api-eval-edit");
  evo_project* p = nullptr;
  CHECK(evo_project_create(e, R"({"name":"Eval"})", &p) == EVO_OK);
  char* raw = nullptr;
  CHECK(evo_project_get_json(p, nullptr, &raw) == EVO_OK);
  const std::string compId = json::parse(take(raw))["mainCompositionId"];

  // Empty composition.
  json r = evaluate(p, 0);
  CHECK(r["t"] == 0);
  CHECK(r["layers"].is_object() && r["layers"].empty());

  std::vector<char> tx(4096);
  std::snprintf(tx.data(), tx.size(), kAddLayer, compId.c_str());
  CHECK(evo_apply_tx(p, tx.data(), nullptr) == EVO_OK);
  const char* id = "01JH0000000000000000000001";
  r = evaluate(p, 0)["layers"][id];
  CHECK(r["active"] == true);
  CHECK(r["local"] == 0);
  CHECK(closeArr(r["position"], json{540, 960}));
  CHECK(closeArr(r["world"], json{1, 0, 0, 1, 540, 960}));
  CHECK(closeArr(r["color"], json{1, 1, 1, 1}));

  // layer.move shifts layer-local time.
  CHECK(evo_apply_tx(p, R"({"label":"сдвиг","ops":[{"op":"layer.move","layerId":"01JH0000000000000000000001","offset":705600000}]})",
                     nullptr) == EVO_OK);
  r = evaluate(p, 0)["layers"][id];
  CHECK(r["local"] == -705600000);
  CHECK(r["active"] == false);
  CHECK(evaluate(p, 705600000)["layers"][id]["local"] == 0);

  // Gesture: the document changes, the revision does not; evaluation follows.
  const int64_t rev = evo_project_revision(p);
  CHECK(evo_gesture_begin(p, "перемещение") == EVO_OK);
  for (int x : {600, 700}) {
    const std::string op = R"({"op":"prop.set","layerId":"01JH0000000000000000000001","prop":"transform.position","value":[)" +
                           std::to_string(x) + ",960]}";
    CHECK(evo_gesture_apply(p, op.c_str()) == EVO_OK);
    CHECK(evo_project_revision(p) == rev);
    r = evaluate(p, 705600000)["layers"][id];
    CHECK(closeArr(r["position"], json{x, 960}));
    CHECK(closeArr(r["world"], json{1, 0, 0, 1, x, 960}));
  }
  CHECK(evo_gesture_end(p, 0) == EVO_OK);  // cancelled: back to the original
  CHECK(closeArr(evaluate(p, 705600000)["layers"][id]["position"], json{540, 960}));

  CHECK(evo_gesture_begin(p, "перемещение") == EVO_OK);
  CHECK(evo_gesture_apply(
            p, R"({"op":"prop.set","layerId":"01JH0000000000000000000001","prop":"transform.position","value":[100,200]})") ==
        EVO_OK);
  CHECK(evo_gesture_end(p, 1) == EVO_OK);
  CHECK(closeArr(evaluate(p, 705600000)["layers"][id]["position"], json{100, 200}));

  CHECK(evo_undo(p, nullptr) == EVO_OK);
  CHECK(closeArr(evaluate(p, 705600000)["layers"][id]["position"], json{540, 960}));
  CHECK(evo_redo(p, nullptr) == EVO_OK);
  CHECK(closeArr(evaluate(p, 705600000)["layers"][id]["position"], json{100, 200}));

  // Keyframes added after a cached evaluation are seen.
  CHECK(evo_apply_tx(p, R"({"label":"ключи","ops":[
      {"op":"key.set","layerId":"01JH0000000000000000000001","prop":"transform.opacity","keyId":"01JH000000000000000000K001","t":0,"v":0},
      {"op":"key.set","layerId":"01JH0000000000000000000001","prop":"transform.opacity","keyId":"01JH000000000000000000K002","t":705600000,"v":1}]})",
                     nullptr) == EVO_OK);
  CHECK(closeNum(evaluate(p, 705600000 + 352800000)["layers"][id]["opacity"], 0.5));

  // Argument errors.
  char* out = nullptr;
  CHECK(evo_project_evaluate(nullptr, 0, &out) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_project_evaluate(p, 0, nullptr) == EVO_ERR_INVALID_ARGUMENT);

  evo_project_close(p);
  evo_engine_destroy(e);
}
