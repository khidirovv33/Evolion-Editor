// Preview / render C API on the host (ADR-0008): no surfaces here, so this
// covers argument checks, seek/playhead, fonts, offscreen frames and the
// document-change wake-up the Android preview thread relies on.
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "../api/src/internal.h"  // evo_project::version / previewWake
#include "check.h"
#include "evolion_engine.h"

namespace {

evo_engine* makeEngine(const char* sub) {
  const std::string dir = (check::workDir() / sub).string();
  evo_engine_config cfg{};
  cfg.struct_size = sizeof cfg;
  cfg.projects_dir = dir.c_str();
  evo_engine* e = nullptr;
  CHECK(evo_engine_create(&cfg, &e) == EVO_OK);
  return e;
}

evo_project* makeProject(evo_engine* e) {
  evo_project* p = nullptr;
  CHECK(evo_project_create(e, R"({"name":"Preview","width":1080,"height":1920,"background":[1,0,0,1]})", &p) ==
        EVO_OK);
  return p;
}

std::string mainCompId(evo_project* p) {
  char* out = nullptr;
  CHECK(evo_project_get_json(p, nullptr, &out) == EVO_OK);
  const json doc = json::parse(out ? out : "{}");
  evo_free(out);
  return doc.value("mainCompositionId", "");
}

std::string addSolidTx(const std::string& compId, const char* id) {
  json layer = {{"id", id},
                {"kind", "solid"},
                {"name", "Плашка"},
                {"visible", true},
                {"locked", false},
                {"time", {{"offset", 0}, {"in", 0}, {"out", 2116800000}}},
                {"transform",
                 {{"anchor", {{"value", {50, 50}}}},
                  {"position", {{"value", {540, 960}}}},
                  {"scale", {{"value", {1, 1}}}},
                  {"rotation", {{"value", 0}}},
                  {"opacity", {{"value", 1}}}}},
                {"width", 100},
                {"height", 100},
                {"color", {{"value", {0, 0, 1, 1}}}}};
  json tx = {{"label", "плашка"},
             {"ops", {{{"op", "layer.add"}, {"compositionId", compId}, {"index", 0}, {"layer", layer}}}}};
  return tx.dump();
}

bool isRed(const uint8_t* px) { return px[0] == 255 && px[1] == 0 && px[2] == 0 && px[3] == 255; }

}  // namespace

TEST("preview: surfaces are unsupported on the host, detaching is fine") {
  evo_engine* e = makeEngine("preview_surface");
  evo_project* p = makeProject(e);
  int dummy = 0;
  CHECK(evo_preview_set_surface(p, &dummy, 100, 100) == EVO_ERR_UNSUPPORTED_MEDIA);
  CHECK(evo_preview_set_surface(p, nullptr, 0, 0) == EVO_OK);
  CHECK(evo_preview_set_surface(nullptr, nullptr, 0, 0) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_preview_set_quality(p, EVO_QUALITY_QUARTER) == EVO_OK);
  CHECK(evo_preview_set_quality(p, static_cast<evo_preview_quality>(42)) == EVO_ERR_INVALID_ARGUMENT);
  evo_project_close(p);
  evo_engine_destroy(e);
}

TEST("preview: seek and playhead round trip") {
  evo_engine* e = makeEngine("preview_seek");
  evo_project* p = makeProject(e);
  CHECK(evo_playhead(p) == 0);
  CHECK(evo_seek(p, EVO_TICKS_PER_SECOND * 3 / 2, 1) == EVO_OK);
  CHECK(evo_playhead(p) == EVO_TICKS_PER_SECOND * 3 / 2);
  CHECK(evo_seek(p, 7, 0) == EVO_OK);
  CHECK(evo_playhead(p) == 7);
  CHECK(evo_seek(nullptr, 0, 1) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_playhead(nullptr) == 0);
  evo_project_close(p);
  evo_engine_destroy(e);
}

TEST("preview: hit test needs a surface") {
  evo_engine* e = makeEngine("preview_hit");
  evo_project* p = makeProject(e);
  char* id = nullptr;
  CHECK(evo_preview_hit_test(p, 10, 10, &id) == EVO_ERR_INVALID_OPERATION);
  CHECK(id == nullptr);
  CHECK(evo_preview_hit_test(p, 10, 10, nullptr) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_play(p) != EVO_OK);  // out of scope in step 06 (ADR-0008)
  evo_project_close(p);
  evo_engine_destroy(e);
}

TEST("render api: bad arguments") {
  evo_engine* e = makeEngine("render_args");
  evo_project* p = makeProject(e);
  std::vector<uint8_t> px(16 * 16 * 4);
  CHECK(evo_render_frame(nullptr, 0, 16, 16, px.data(), 64) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_render_frame(p, 0, 16, 16, nullptr, 64) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_render_frame(p, 0, 0, 16, px.data(), 64) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_render_frame(p, 0, 16, -1, px.data(), 64) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_render_frame(p, 0, 16, 16, px.data(), 63) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_render_frame(p, 0, 9000, 16, px.data(), 9000 * 4) == EVO_ERR_INVALID_ARGUMENT);
  evo_project_close(p);
  evo_engine_destroy(e);
}

TEST("render api: register fonts") {
  evo_engine* e = makeEngine("render_fonts");
  const uint8_t garbage[4] = {1, 2, 3, 4};
  CHECK(evo_engine_register_font(e, "Junk", 400, 0, garbage, sizeof garbage) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_engine_register_font(nullptr, "Junk", 400, 0, garbage, sizeof garbage) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_engine_register_font(e, nullptr, 400, 0, garbage, sizeof garbage) == EVO_ERR_INVALID_ARGUMENT);

  std::ifstream f(EVO_FONT_PATH, std::ios::binary);
  const std::vector<uint8_t> ttf((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  CHECK(ttf.size() > 1000);
  CHECK(evo_engine_register_font(e, "Inter", 50, 0, ttf.data(), ttf.size()) == EVO_ERR_INVALID_ARGUMENT);
  CHECK(evo_engine_register_font(e, "Inter", 400, 0, ttf.data(), ttf.size()) == EVO_OK);
  CHECK(evo_engine_register_font(e, "Inter", 700, 0, ttf.data(), ttf.size()) == EVO_OK);
  evo_engine_destroy(e);
}

TEST("render api: frame shows the background, also after edits") {
  evo_engine* e = makeEngine("render_frame");
  evo_project* p = makeProject(e);
  const int w = 54, h = 96;  // composition aspect: no letterbox
  std::vector<uint8_t> px(size_t(w) * h * 4 + 64, 0);
  CHECK(evo_render_frame(p, 0, w, h, px.data(), size_t(w) * 4) == EVO_OK);
  CHECK(isRed(&px[0]));
  CHECK(isRed(&px[(size_t(h - 1) * w + (w - 1)) * 4]));

  const std::string tx = addSolidTx(mainCompId(p), "01JH000000000000000000SP01");
  CHECK(evo_apply_tx(p, tx.c_str(), nullptr) == EVO_OK);
  // Padded stride: the renderer must honour it.
  const size_t stride = size_t(w) * 4 + 16;
  std::vector<uint8_t> px2(stride * h, 0);
  CHECK(evo_render_frame(p, 0, w, h, px2.data(), stride) == EVO_OK);
  CHECK(isRed(&px2[0]));
  CHECK(isRed(&px2[stride * (h - 1)]));  // corner, away from the centred 100×100 solid
  evo_project_close(p);
  evo_engine_destroy(e);
}

TEST("preview: document changes bump the version and wake the preview") {
  evo_engine* e = makeEngine("preview_wake");
  evo_project* p = makeProject(e);
  CHECK(evo_seek(p, 0, 1) == EVO_OK);  // creates the preview
  CHECK(static_cast<bool>(p->previewWake));
  CHECK(p->preview != nullptr);

  uint64_t v = p->version.load();
  const std::string tx = addSolidTx(mainCompId(p), "01JH000000000000000000SP02");
  CHECK(evo_apply_tx(p, tx.c_str(), nullptr) == EVO_OK);
  CHECK(p->version.load() > v);

  v = p->version.load();
  CHECK(evo_gesture_begin(p, "drag") == EVO_OK);
  const char* move =
      R"({"op":"prop.set","layerId":"01JH000000000000000000SP02","prop":"transform.position","value":[100,100]})";
  const evo_status moved = evo_gesture_apply(p, move);
  if (moved != EVO_OK) std::printf("    gesture_apply: %s\n", evo_last_error());
  CHECK(moved == EVO_OK);
  CHECK(p->version.load() > v);
  v = p->version.load();
  CHECK(evo_gesture_end(p, 1) == EVO_OK);
  CHECK(p->version.load() > v);

  v = p->version.load();
  CHECK(evo_undo(p, nullptr) == EVO_OK);
  CHECK(p->version.load() > v);
  v = p->version.load();
  CHECK(evo_redo(p, nullptr) == EVO_OK);
  CHECK(p->version.load() > v);

  // Rendering while a gesture is open works (renders the live state).
  CHECK(evo_gesture_begin(p, "drag") == EVO_OK);
  std::vector<uint8_t> px(16 * 16 * 4);
  CHECK(evo_render_frame(p, 0, 16, 16, px.data(), 64) == EVO_OK);
  // Closing with an open gesture and a live preview must not hang.
  evo_project_close(p);
  evo_engine_destroy(e);
}
