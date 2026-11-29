// C API end to end: the same calls Flutter makes through engine_bridge.
#include <cstring>
#include <string>
#include <vector>

#include "check.h"
#include "evolion_engine.h"
#include "nlohmann/json.hpp"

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
