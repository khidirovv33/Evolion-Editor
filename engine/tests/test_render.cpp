// Renderer tests (ADR-0008): golden images in tests/golden, unit checks.
//
// Goldens are written when EVO_UPDATE_GOLDEN=1, otherwise compared with a
// tolerance (per-channel difference <= 2 on >= 99.9% of pixels) so other
// compilers and CPUs (Android arm64) match. PNGs hold the renderer's output
// bytes as is (premultiplied alpha).
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <string>
#include <vector>

#include "../third_party/stb/stb_image.h"
#include "../third_party/stb/stb_image_write.h"
#include "check.h"
#include "evo/render.h"

namespace {

using nlohmann::json;
using evo::render::FontRegistry;
using evo::render::Settings;
constexpr int64_t S = 705'600'000;  // ticks per second

// ------------------------------------------------------------- doc builders

json val(json v) { return {{"value", std::move(v)}}; }

json keys(json v0, json v1, int64_t t1, const char* interp = "linear") {
  return {{"keys", {{{"id", "K0"}, {"t", 0}, {"v", std::move(v0)}, {"interp", interp}},
                    {{"id", "K1"}, {"t", t1}, {"v", std::move(v1)}}}}};
}

json transform(double x, double y, double rot = 0, double sx = 1, double sy = 1, double opacity = 1) {
  return {{"anchor", val({0, 0})},     {"position", val({x, y})},       {"scale", val({sx, sy})},
          {"rotation", val(rot)},       {"opacity", val(opacity)}};
}

json layer(const std::string& id, const std::string& kind, json tr) {
  return {{"id", id},          {"kind", kind},     {"name", id},         {"visible", true},
          {"locked", false},   {"time", {{"offset", 0}, {"in", 0}, {"out", 10 * S}}},
          {"transform", std::move(tr)}};
}

json solidFill(double r, double g, double b, double a = 1) { return {{"type", "solid"}, {"color", val({r, g, b, a})}}; }

json shape(const std::string& id, json tr, json geometry, json fill, json stroke = nullptr) {
  json l = layer(id, "shape", std::move(tr));
  l["shape"] = {{"geometry", std::move(geometry)}};
  if (!fill.is_null()) l["shape"]["fill"] = std::move(fill);
  if (!stroke.is_null()) l["shape"]["stroke"] = std::move(stroke);
  return l;
}

json rect(double w, double h, double radius = 0) {
  return {{"type", "rect"}, {"size", val({w, h})}, {"radius", val(radius)}};
}
json ellipse(double w, double h) { return {{"type", "ellipse"}, {"size", val({w, h})}}; }

json stroke(double width, json color, const char* join = "miter", const char* cap = "butt",
            json dash = json::array()) {
  json s = {{"width", val(width)}, {"color", val(std::move(color))}, {"join", join}, {"cap", cap}};
  if (!dash.empty()) s["dash"] = std::move(dash);
  return s;
}

json text(const std::string& id, json tr, const std::string& content, double size, const char* align,
          json color = {1, 1, 1, 1}, int weight = 400) {
  json l = layer(id, "text", std::move(tr));
  l["text"] = {{"content", val(content)},
               {"font", {{"family", "Inter"}, {"weight", weight}, {"italic", false}}},
               {"size", val(size)},
               {"color", val(std::move(color))},
               {"align", align}};
  return l;
}

json project(int w, int h, json layers, json bg = {0.08, 0.09, 0.11, 1}, const char* compositing = "gamma") {
  return {{"format", "evolion.project"},
          {"schemaVersion", 1},
          {"id", "P"},
          {"settings", {{"colorSpace", "srgb"}, {"audioSampleRate", 48000}, {"previewQuality", "auto"},
                        {"compositing", compositing}}},
          {"assets", json::array()},
          {"compositions", {{{"id", "C"},
                             {"name", "Main"},
                             {"width", w},
                             {"height", h},
                             {"frameRate", {{"num", 30}, {"den", 1}}},
                             {"duration", 10 * S},
                             {"background", std::move(bg)},
                             {"layers", std::move(layers)},
                             {"markers", json::array()}}}},
          {"mainCompositionId", "C"}};
}

// ------------------------------------------------------------------ helpers

const FontRegistry& fonts() {
  static FontRegistry reg;
  static bool loaded = false;
  if (!loaded) {
    loaded = true;
    std::ifstream f(EVO_FONT_PATH, std::ios::binary);
    const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
    CHECK(reg.add("Inter", 400, false, bytes.data(), bytes.size()));
  }
  return reg;
}

std::vector<uint8_t> render(const json& doc, int w, int h, int64_t t = 0, Settings s = {}) {
  std::vector<uint8_t> px(size_t(w) * size_t(h) * 4, 0xCD);
  evo::render::renderFrame(doc, t, w, h, px.data(), size_t(w) * 4, fonts(), s);
  return px;
}

const uint8_t* at(const std::vector<uint8_t>& px, int w, int x, int y) { return px.data() + (size_t(y) * size_t(w) + size_t(x)) * 4; }

bool near(const uint8_t* p, int r, int g, int b, int a, int tol = 2) {
  return std::abs(p[0] - r) <= tol && std::abs(p[1] - g) <= tol && std::abs(p[2] - b) <= tol && std::abs(p[3] - a) <= tol;
}

/// Compares with (or writes) tests/golden/<name>.png.
bool golden(const std::string& name, const std::vector<uint8_t>& px, int w, int h) {
  const std::string path = std::string(EVO_GOLDEN_DIR) + "/" + name + ".png";
  const char* update = std::getenv("EVO_UPDATE_GOLDEN");
  if (update && std::string(update) == "1") {
    if (!stbi_write_png(path.c_str(), w, h, 4, px.data(), w * 4)) {
      std::printf("    cannot write %s\n", path.c_str());
      return false;
    }
    return true;
  }
  int gw = 0, gh = 0, n = 0;
  unsigned char* g = stbi_load(path.c_str(), &gw, &gh, &n, 4);
  if (!g) {
    std::printf("    missing golden %s (run with EVO_UPDATE_GOLDEN=1)\n", path.c_str());
    return false;
  }
  bool ok = gw == w && gh == h;
  if (ok) {
    size_t bad = 0, maxDiff = 0;
    for (size_t i = 0; i < size_t(w) * size_t(h); ++i) {
      size_t d = 0;
      for (size_t c = 0; c < 4; ++c) d = std::max<size_t>(d, size_t(std::abs(int(g[i * 4 + c]) - int(px[i * 4 + c]))));
      maxDiff = std::max(maxDiff, d);
      if (d > 2) ++bad;
    }
    ok = double(bad) <= 0.001 * double(w) * double(h);
    if (!ok) {
      std::printf("    %s: %zu pixels differ by more than 2 (max %zu)\n", name.c_str(), bad, maxDiff);
      const std::string got = (check::workDir() / (name + ".got.png")).string();
      stbi_write_png(got.c_str(), w, h, 4, px.data(), w * 4);
    }
  }
  stbi_image_free(g);
  return ok;
}

bool goldenDoc(const std::string& name, const json& doc, int w, int h, int64_t t = 0, Settings s = {}) {
  return golden(name, render(doc, w, h, t, s), w, h);
}

}  // namespace

// ---------------------------------------------------------------- goldens

TEST("render: solid layer, rotated") {
  json l = layer("S", "solid", transform(48, 32, 15));
  l["color"] = val({0.9, 0.2, 0.2, 1});
  l["width"] = 50;
  l["height"] = 30;
  const json doc = project(96, 64, {l});
  const auto px = render(doc, 96, 64);
  CHECK(near(at(px, 96, 48, 32), 230, 51, 51, 255));        // centre: layer colour
  CHECK(near(at(px, 96, 2, 2), 20, 23, 28, 255));           // corner: background
  CHECK(golden("solid", px, 96, 64));
}

TEST("render: rectangles with and without corner radius") {
  const json doc = project(128, 64, {shape("A", transform(34, 32), rect(52, 44, 14), solidFill(0.2, 0.7, 0.9)),
                                     shape("B", transform(94, 32, 10), rect(44, 30), solidFill(0.95, 0.75, 0.2))});
  const auto px = render(doc, 128, 64);
  CHECK(near(at(px, 128, 34, 32), 51, 179, 230, 255));
  CHECK(near(at(px, 128, 9, 11), 20, 23, 28, 255));  // rounded corner cut away
  CHECK(golden("rect_radius", px, 128, 64));
}

TEST("render: ellipse") {
  const json doc = project(96, 64, {shape("E", transform(48, 32, 20), ellipse(80, 40), solidFill(0.5, 0.9, 0.4))});
  const auto px = render(doc, 96, 64);
  CHECK(near(at(px, 96, 48, 32), 128, 230, 102, 255));
  CHECK(golden("ellipse", px, 96, 64));
}

TEST("render: star and polygon (sharp and rounded)") {
  auto star = [](double round) {
    return json{{"type", "star"}, {"points", 5}, {"outerRadius", val(28)}, {"innerRadius", val(12)}, {"roundness", val(round)}};
  };
  auto poly = [](double round) {
    return json{{"type", "polygon"}, {"points", 6}, {"radius", val(28)}, {"roundness", val(round)}};
  };
  const json doc = project(256, 64, {shape("S1", transform(32, 34), star(0), solidFill(1, 0.8, 0.2)),
                                     shape("S2", transform(96, 34), star(0.6), solidFill(1, 0.8, 0.2)),
                                     shape("P1", transform(160, 32), poly(0), solidFill(0.4, 0.6, 1)),
                                     shape("P2", transform(224, 32), poly(0.8), solidFill(0.4, 0.6, 1))});
  const auto px = render(doc, 256, 64);
  CHECK(near(at(px, 256, 32, 34), 255, 204, 51, 255));
  CHECK(near(at(px, 256, 32, 12), 255, 204, 51, 255, 2));  // star tip points up
  CHECK(golden("star_polygon", px, 256, 64));
}

TEST("render: bezier path, closed fill and open stroke") {
  const json heart = {{"type", "path"},
                      {"path", val({{"closed", true},
                                    {"vertices",
                                     {{{"p", {0, -10}}, {"in", {-10, -20}}, {"out", {10, -20}}},
                                      {{"p", {0, 26}}, {"in", {30, -16}}, {"out", {-30, -16}}}}}})}};
  const json wave = {{"type", "path"},
                     {"path", val({{"closed", false},
                                   {"vertices",
                                    {{{"p", {-40, 0}}, {"out", {15, -30}}},
                                     {{"p", {0, 0}}, {"in", {-15, 30}}, {"out", {15, -30}}},
                                     {{"p", {40, 0}}, {"in", {-15, 30}}}}}})}};
  const json doc = project(160, 64, {shape("H", transform(36, 30), heart, solidFill(0.95, 0.3, 0.4)),
                                     shape("W", transform(110, 32), wave, nullptr,
                                           stroke(4, {0.3, 0.9, 0.8, 1}, "round", "round"))});
  const auto px = render(doc, 160, 64);
  CHECK(near(at(px, 160, 36, 30), 242, 77, 102, 255));
  CHECK(golden("path", px, 160, 64));
}

TEST("render: stroke joins, caps and dashes") {
  const json zig = {{"type", "path"},
                    {"path", val({{"closed", false},
                                  {"vertices", {{{"p", {-30, 14}}}, {{"p", {-10, -14}}}, {{"p", {10, 14}}}, {{"p", {30, -14}}}}}})}};
  const json white = {0.95, 0.95, 0.95, 1};
  const json doc = project(
      256, 128,
      {shape("J1", transform(44, 34), zig, nullptr, stroke(8, white, "miter", "butt")),
       shape("J2", transform(128, 34), zig, nullptr, stroke(8, white, "round", "round")),
       shape("J3", transform(212, 34), zig, nullptr, stroke(8, white, "bevel", "square")),
       shape("D1", transform(64, 94), ellipse(80, 48), solidFill(0.2, 0.3, 0.6),
             stroke(5, {1, 0.6, 0.2, 1}, "miter", "butt", {12, 6})),
       shape("D2", transform(186, 94), rect(90, 44, 10), nullptr,
             stroke(4, {0.4, 0.9, 0.5, 1}, "round", "round", {0, 9}))});
  CHECK(goldenDoc("stroke", doc, 256, 128));
}

TEST("render: linear and radial gradients") {
  const json lin = {{"type", "linear"},
                    {"stops", {{{"at", 0}, {"color", val({1, 0.2, 0.3, 1})}},
                               {{"at", 0.5}, {"color", val({1, 0.9, 0.2, 1})}},
                               {{"at", 1}, {"color", val({0.2, 0.5, 1, 1})}}}},
                    {"start", val({-50, 0})},
                    {"end", val({50, 0})}};
  const json rad = {{"type", "radial"},
                    {"stops", {{{"at", 0}, {"color", val({1, 1, 1, 1})}}, {{"at", 1}, {"color", val({0.1, 0.8, 0.7, 0})}}}},
                    {"start", val({0, 0})},
                    {"end", val({40, 0})}};
  const json doc = project(256, 96, {shape("L", transform(64, 48), rect(100, 70, 8), lin),
                                     shape("R", transform(190, 48), ellipse(80, 80), rad)});
  const auto px = render(doc, 256, 96);
  CHECK(near(at(px, 256, 15, 48), 255, 51, 77, 255, 12));  // left end ≈ first stop
  CHECK(near(at(px, 256, 112, 48), 51, 128, 255, 255, 12));  // right end ≈ last stop
  CHECK(near(at(px, 256, 190, 48), 255, 255, 255, 255, 6));  // radial centre
  CHECK(golden("gradients", px, 256, 96));
}

TEST("render: layer opacity (fill and stroke composited as one layer)") {
  const json doc = project(128, 64, {shape("A", transform(48, 32, 0, 1, 1, 0.5), ellipse(52, 52), solidFill(1, 0.3, 0.2),
                                           stroke(8, {1, 1, 1, 1})),
                                     shape("B", transform(80, 32), rect(52, 40), solidFill(0.2, 0.5, 1))});
  const auto px = render(doc, 128, 64);
  // Fill under the stroke must not show through: stroke pixel = 50% white over blue.
  CHECK(near(at(px, 128, 70, 32), 153, 191, 255, 255, 2));
  CHECK(golden("opacity", px, 128, 64));
}

TEST("render: group opacity and nested transforms") {
  json inner = layer("G2", "group", transform(30, 0, 45, 0.5, 0.5));
  inner["layers"] = {shape("C", transform(0, 0), rect(60, 60), solidFill(0.3, 1, 0.5))};
  json outer = layer("G1", "group", transform(64, 48, 0, 1, 1, 0.5));
  outer["layers"] = {inner, shape("A", transform(-20, 0), rect(50, 50), solidFill(1, 0.3, 0.3)),
                     shape("B", transform(0, 10), rect(50, 50), solidFill(0.3, 0.4, 1))};
  const json doc = project(128, 96, {outer}, {0, 0, 0, 1});
  const auto px = render(doc, 128, 96);
  // Overlap of A (above) and B inside the group: only A shows, at half opacity.
  CHECK(near(at(px, 128, 54, 50), 128, 38, 38, 255, 2));
  // Nested child: world = G1 · G2 · C → centred at (94, 48), rotated 45°, 30 px wide.
  CHECK(near(at(px, 128, 94, 48), 38, 128, 64, 255, 2));
  CHECK(near(at(px, 128, 110, 30), 0, 0, 0, 255, 2));
  CHECK(golden("group", px, 128, 96));
}

TEST("render: all 16 blend modes") {
  static const char* modes[] = {"normal",     "multiply",  "screen",    "overlay",   "add",       "darken",
                                "lighten",    "difference", "softLight", "hardLight", "colorDodge", "colorBurn",
                                "hue",        "saturation", "color",     "luminosity"};
  const json backdrop = {{"type", "linear"},
                         {"stops", {{{"at", 0}, {"color", val({0.1, 0.3, 0.9, 1})}},
                                    {{"at", 0.5}, {"color", val({0.5, 0.5, 0.5, 1})}},
                                    {{"at", 1}, {"color", val({1, 0.9, 0.3, 1})}}}},
                         {"start", val({-128, -128})},
                         {"end", val({128, 128})}};
  json layers = json::array();
  for (int i = 0; i < 16; ++i) {
    json l = shape(std::string("M") + std::to_string(i), transform(32 + 64 * (i % 4), 32 + 64 * (i / 4)),
                   ellipse(48, 48), solidFill(0.9, 0.3, 0.5, 0.9));
    l["blendMode"] = modes[i];
    layers.push_back(l);
  }
  layers.push_back(shape("BG", transform(128, 128), rect(256, 256), backdrop));
  const json doc = project(256, 256, layers);
  CHECK(goldenDoc("blend_modes", doc, 256, 256));
}

TEST("render: blend mode formulas on flat colours") {
  auto cell = [](const char* mode, json top, json bottom) {
    json a = shape("T", transform(8, 8), rect(16, 16), solidFill(top[0], top[1], top[2]));
    a["blendMode"] = mode;
    const json doc = project(16, 16, {a, shape("B", transform(8, 8), rect(16, 16), solidFill(bottom[0], bottom[1], bottom[2]))});
    auto px = render(doc, 16, 16);
    return std::vector<int>{px[8 * 64 + 32], px[8 * 64 + 33], px[8 * 64 + 34], px[8 * 64 + 35]};
  };
  auto is = [](const std::vector<int>& p, int r, int g, int b) {
    return std::abs(p[0] - r) <= 1 && std::abs(p[1] - g) <= 1 && std::abs(p[2] - b) <= 1 && p[3] == 255;
  };
  CHECK(is(cell("multiply", {0.5, 1, 0.2}, {0.6, 0.4, 1}), 77, 102, 51));
  CHECK(is(cell("screen", {0.5, 0, 0.2}, {0.6, 0.4, 1}), 204, 102, 255));
  CHECK(is(cell("difference", {0.5, 1, 0.2}, {0.6, 0.4, 1}), 26, 153, 204));
  CHECK(is(cell("add", {0.5, 0.8, 0.2}, {0.6, 0.4, 0.1}), 255, 255, 77));
  CHECK(is(cell("darken", {0.5, 1, 0.2}, {0.6, 0.4, 1}), 128, 102, 51));
  CHECK(is(cell("lighten", {0.5, 1, 0.2}, {0.6, 0.4, 1}), 153, 255, 255));
  CHECK(is(cell("luminosity", {1, 1, 1}, {1, 0, 0}), 255, 255, 255));
  CHECK(is(cell("color", {1, 0, 0}, {0.5, 0.5, 0.5}), 255, 73, 73));
}

TEST("render: gamma vs linear compositing") {
  const json layers = {shape("W", transform(32, 16, 0, 1, 1, 0.5), rect(64, 32), solidFill(1, 1, 1)),
                       shape("G", transform(32, 48), rect(64, 32),
                             {{"type", "linear"},
                              {"stops", {{{"at", 0}, {"color", val({1, 0, 0, 1})}}, {{"at", 1}, {"color", val({0, 1, 0, 1})}}}},
                              {"start", val({-32, 0})},
                              {"end", val({32, 0})}})};
  const json doc = project(64, 64, layers, {0, 0, 0, 1});
  Settings lin;
  lin.linear = true;
  const auto g = render(doc, 64, 64);
  const auto l = render(doc, 64, 64, 0, lin);
  CHECK(near(at(g, 64, 32, 16), 128, 128, 128, 255, 1));  // 50% white over black, sRGB values
  CHECK(near(at(l, 64, 32, 16), 188, 188, 188, 255, 1));  // same in linear light
  CHECK(golden("compositing_gamma", g, 64, 64));
  CHECK(golden("compositing_linear", l, 64, 64));
}

TEST("render: text, multi-line, left / center / right") {
  // The block (widest line × lines·1.2·size) is centred on the layer origin
  // (red cross); lines align inside the block.
  json layers = json::array();
  const char* aligns[] = {"left", "center", "right"};
  const json colors[] = {{1, 1, 1, 1}, {0.4, 0.9, 0.8, 1}, {1, 0.7, 0.3, 1}};
  for (int i = 0; i < 3; ++i) {
    const double x = 44 + 84 * i;
    layers.push_back(text("T" + std::to_string(i), transform(x, 48), "Evolion\nmotion", 22, aligns[i], colors[i]));
    layers.push_back(shape("V" + std::to_string(i), transform(x, 48), rect(1, 96), solidFill(1, 0, 0, 0.6)));
    layers.push_back(shape("H" + std::to_string(i), transform(x, 48), rect(80, 1), solidFill(1, 0, 0, 0.6)));
  }
  CHECK(goldenDoc("text", project(256, 96, layers), 256, 96));
}

TEST("render: text tracking, stroke and background") {
  json t = text("T", transform(96, 32), "AVATAR", 30, "center", {1, 1, 1, 1});
  t["text"]["tracking"] = val(4);
  t["text"]["stroke"] = stroke(3, {0.9, 0.2, 0.4, 1}, "round", "round");
  t["text"]["background"] = {{"color", val({0.2, 0.3, 0.6, 1})}, {"padding", val(6)}, {"radius", val(8)}};
  CHECK(goldenDoc("text_style", project(192, 64, {t}), 192, 64));
}

TEST("render: letterbox keeps outside pixels transparent") {
  const json doc = project(200, 100, {shape("E", transform(100, 50), ellipse(180, 80), solidFill(1, 0.6, 0.1))},
                           {0.1, 0.1, 0.3, 1});
  const auto px = render(doc, 64, 64);
  CHECK(near(at(px, 64, 32, 2), 0, 0, 0, 0, 0));    // above the composition
  CHECK(near(at(px, 64, 32, 61), 0, 0, 0, 0, 0));   // below
  CHECK(near(at(px, 64, 1, 17), 26, 26, 77, 255));  // composition background
  CHECK(near(at(px, 64, 32, 32), 255, 153, 26, 255));
  CHECK(golden("letterbox", px, 64, 64));
  Settings noBg;
  noBg.background = false;
  const auto clear = render(doc, 64, 64, 0, noBg);
  CHECK(near(at(clear, 64, 1, 17), 0, 0, 0, 0, 0));
}

TEST("render: animated content properties mid-way between keys") {
  json g = {{"type", "rect"}, {"size", keys({20, 20}, {60, 40}, 2 * S)}, {"radius", keys(0, 10, 2 * S)}};
  json fill = {{"type", "solid"}, {"color", keys({1, 0, 0, 1}, {0, 0, 1, 1}, 2 * S)}};
  json st = stroke(2, {1, 1, 1, 1});
  st["width"] = keys(0, 6, 2 * S);
  const json doc = project(96, 64, {shape("A", transform(48, 32), g, fill, st)}, {0, 0, 0, 1});
  const auto px = render(doc, 96, 64, 1 * S);
  // Colour mid-way in linear light: 0.5 linear = 188 in sRGB.
  CHECK(near(at(px, 96, 48, 32), 188, 0, 188, 255, 1));
  // Size 40×30 + stroke 3: edge at x = 48 ± (20 + 1.5).
  CHECK(near(at(px, 96, 48 + 20, 32), 255, 255, 255, 255, 2));
  CHECK(near(at(px, 96, 48 + 23, 32), 0, 0, 0, 255, 2));
  CHECK(golden("animated", px, 96, 64));
}

// ------------------------------------------------------------- unit checks

TEST("render: bad sizes and buffers throw") {
  const json doc = project(64, 64, json::array());
  std::vector<uint8_t> px(64 * 64 * 4);
  CHECK_THROWS(evo::render::renderFrame(doc, 0, 0, 64, px.data(), 256, fonts()));
  CHECK_THROWS(evo::render::renderFrame(doc, 0, 64, -1, px.data(), 256, fonts()));
  CHECK_THROWS(evo::render::renderFrame(doc, 0, 64, 64, px.data(), 255, fonts()));
  CHECK_THROWS(evo::render::renderFrame(doc, 0, 64, 64, nullptr, 256, fonts()));
  CHECK_THROWS(evo::render::hitTest(doc, 0, 0, 0, 1, 1, fonts()));
  // Content never throws: garbage document → transparent frame.
  evo::render::renderFrame(json{{"compositions", 5}}, 0, 64, 64, px.data(), 256, fonts());
  CHECK(px[0] == 0 && px[3] == 0);
  json odd = project(64, 64, {shape("A", transform(32, 32), {{"type", "rect"}, {"size", val("big")}}, solidFill(1, 0, 0)),
                              shape("B", transform(32, 32), {{"type", "star"}, {"points", 2}}, {{"type", "radial"}}),
                              text("T", transform(32, 32), "x", -5, "justify")});
  odd["compositions"][0]["width"] = "wide";
  evo::render::renderFrame(odd, 0, 64, 64, px.data(), 256, fonts());
  CHECK(evo::render::hitTest(odd, 0, 64, 64, 32, 32, fonts()).empty());
}

TEST("render: stride is respected") {
  const json doc = project(16, 16, json::array(), {1, 0, 0, 1});
  std::vector<uint8_t> px(16 * 80, 7);
  evo::render::renderFrame(doc, 0, 16, 16, px.data(), 80, fonts());
  CHECK(px[0] == 255 && px[3] == 255 && px[64] == 7 && px[79] == 7 && px[80] == 255);
}

TEST("render: hitTest picks the topmost painted layer") {
  json grp = layer("G", "group", transform(0, 0));
  grp["layers"] = {shape("inner", transform(150, 50), rect(20, 20), solidFill(0, 1, 0))};
  const json doc = project(200, 100, {shape("top", transform(60, 50), ellipse(40, 40), solidFill(1, 0, 0)),
                                      shape("ring", transform(140, 50), ellipse(60, 60), nullptr, stroke(4, {1, 1, 1, 1})),
                                      grp,
                                      shape("bottom", transform(70, 50), rect(80, 60), solidFill(0, 0, 1))});
  // Rendered at 400×200: 2× scale.
  CHECK(evo::render::hitTest(doc, 0, 400, 200, 120, 100, fonts()) == "top");
  CHECK(evo::render::hitTest(doc, 0, 400, 200, 70, 100, fonts()) == "bottom");     // outside the ellipse
  CHECK(evo::render::hitTest(doc, 0, 400, 200, 300, 100, fonts()) == "inner");     // inside the ring's hole
  CHECK(evo::render::hitTest(doc, 0, 400, 200, 220, 100, fonts()) == "ring");      // on the stroke
  CHECK(evo::render::hitTest(doc, 0, 400, 200, 380, 20, fonts()).empty());         // empty area
  CHECK(evo::render::hitTest(doc, 0, 400, 400, 200, 10, fonts()).empty());         // letterbox
}

TEST("render: hitTest on text glyphs and solids") {
  json s = layer("S", "solid", transform(150, 50));
  s["color"] = val({1, 1, 1, 1});
  s["width"] = 40;
  s["height"] = 40;
  const json doc = project(200, 100, {text("T", transform(50, 50), "I", 60, "center"), s});
  CHECK(evo::render::hitTest(doc, 0, 200, 100, 50, 50, fonts()) == "T");
  CHECK(evo::render::hitTest(doc, 0, 200, 100, 30, 50, fonts()).empty());  // beside the stem of "I"
  CHECK(evo::render::hitTest(doc, 0, 200, 100, 165, 65, fonts()) == "S");
}

TEST("render: hidden, inactive and solo layers") {
  json hidden = shape("H", transform(16, 16), rect(32, 32), solidFill(1, 0, 0));
  hidden["visible"] = false;
  json late = shape("L", transform(16, 16), rect(32, 32), solidFill(0, 1, 0));
  late["time"]["offset"] = 5 * S;
  const json doc = project(32, 32, {hidden, late}, {0, 0, 0, 1});
  CHECK(near(at(render(doc, 32, 32), 32, 16, 16), 0, 0, 0, 255, 0));
  CHECK(near(at(render(doc, 32, 32, 6 * S), 32, 16, 16), 0, 255, 0, 255, 0));

  json a = shape("A", transform(16, 16), rect(32, 32), solidFill(1, 0, 0));
  json b = shape("B", transform(16, 16), rect(16, 16), solidFill(0, 0, 1));
  b["solo"] = true;
  const auto px = render(project(32, 32, {a, b}, {0, 0, 0, 1}), 32, 32);
  CHECK(near(at(px, 32, 16, 16), 0, 0, 255, 255, 0));
  CHECK(near(at(px, 32, 2, 2), 0, 0, 0, 255, 0));
}

TEST("render: font registry picks the nearest weight and rejects junk") {
  FontRegistry reg;
  CHECK(reg.empty());
  const uint8_t junk[16] = {1, 2, 3};
  CHECK(!reg.add("X", 400, false, junk, sizeof junk));
  CHECK(reg.empty());
  // Weight 700 with only 400 registered still renders text (nearest weight).
  const json doc = project(64, 32, {text("T", transform(32, 16), "H", 24, "center", {1, 1, 1, 1}, 700)}, {0, 0, 0, 1});
  const auto px = render(doc, 64, 32);
  int lit = 0;
  for (size_t i = 0; i < px.size(); i += 4) lit += px[i] > 128;
  CHECK(lit > 20);
}

TEST("render: deterministic output") {
  const json doc = project(128, 64, {text("T", transform(64, 20), "Evolion", 20, "center"),
                                     shape("A", transform(40, 40, 33), rect(50, 30, 6), solidFill(1, 0.3, 0.2),
                                           stroke(3, {1, 1, 1, 1}, "round", "round", {5, 3}))});
  CHECK(render(doc, 128, 64, 0) == render(doc, 128, 64, 0));
}

TEST("render: perf, 540x960 frame with 20 shape and text layers") {
  json layers = json::array();
  for (int i = 0; i < 20; ++i) {
    const double x = 540 * (0.15 + 0.7 * ((i * 37) % 20) / 19.0), y = 960 * (0.08 + 0.84 * i / 19.0);
    if (i % 4 == 0) {
      layers.push_back(text("T" + std::to_string(i), transform(x, y, i * 7), "Evolion " + std::to_string(i), 64, "center"));
    } else if (i % 4 == 1) {
      layers.push_back(shape("E" + std::to_string(i), transform(x, y), ellipse(260, 200),
                             {{"type", "radial"},
                              {"stops", {{{"at", 0}, {"color", val({1, 1, 1, 1})}}, {{"at", 1}, {"color", val({0.2, 0.4, 1, 0.3})}}}},
                              {"start", val({0, 0})},
                              {"end", val({130, 0})}},
                             stroke(6, {1, 1, 1, 1})));
    } else if (i % 4 == 2) {
      json l = shape("R" + std::to_string(i), transform(x, y, i * 11, 1, 1, 0.7), rect(300, 180, 24),
                     solidFill(0.9, 0.4, 0.2), stroke(8, {0.1, 0.1, 0.1, 1}, "round", "round", {20, 10}));
      l["blendMode"] = "screen";
      layers.push_back(l);
    } else {
      layers.push_back(shape("S" + std::to_string(i), transform(x, y, i * 5),
                             {{"type", "star"}, {"points", 7}, {"outerRadius", val(140)}, {"innerRadius", val(60)}},
                             solidFill(0.3, 0.9, 0.6)));
    }
  }
  std::vector<uint8_t> px(540 * 960 * 4);
  auto time = [&](const json& doc) {
    evo::render::renderFrame(doc, 0, 540, 960, px.data(), 540 * 4, fonts());  // warm-up
    const int n = 10;
    const auto t0 = std::chrono::steady_clock::now();
    for (int i = 0; i < n; ++i) evo::render::renderFrame(doc, i * S / 30, 540, 960, px.data(), 540 * 4, fonts());
    return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count() / n;
  };
  const double empty = time(project(1080, 1920, json::array()));
  const double ms = time(project(1080, 1920, layers));
  std::printf("    540x960: empty %.2f ms/frame, 20 layers %.2f ms/frame\n", empty, ms);
  CHECK(ms < 1000);
}

TEST("render: 1000 nested groups neither crash nor exhaust memory (nesting cap)") {
  json l = layer("S", "solid", transform(16, 16, 0));
  l["color"] = val({1, 0, 0, 1});
  l["width"] = 8;
  l["height"] = 8;
  json inner = l;
  for (int i = 0; i < 1000; ++i) {
    json g = layer("G" + std::to_string(i), "group", transform(0, 0, 0));
    g["transform"]["opacity"] = val(0.99);  // forces an isolated canvas per level
    g["layers"] = json::array({inner});
    inner = g;
  }
  const json doc = project(32, 32, {inner});
  const auto px = render(doc, 32, 32);
  CHECK(near(at(px, 32, 1, 1), 20, 23, 28, 255));  // background drawn, nothing else
  CHECK(evo::render::hitTest(doc, 0, 32, 32, 16, 16, fonts()).empty());
}

TEST("render: truncated or malformed fonts are rejected") {
  std::ifstream f(EVO_FONT_PATH, std::ios::binary);
  const std::vector<uint8_t> bytes((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
  FontRegistry reg;
  CHECK(!reg.add("Inter", 400, false, bytes.data(), 4096));              // tables point past the end
  CHECK(!reg.add("Inter", 400, false, bytes.data(), 12));                // header only
  std::vector<uint8_t> bad = bytes;
  bad[4] = 0xFF;                                                         // numTables overflows the data
  bad[5] = 0xFF;
  CHECK(!reg.add("Inter", 400, false, bad.data(), bad.size()));
  CHECK(reg.add("Inter", 400, false, bytes.data(), bytes.size()));
}
