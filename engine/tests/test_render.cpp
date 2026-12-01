// Renderer tests (ADR-0008): golden images in tests/golden, render C API.
#include "check.h"
#include "evo/render.h"

TEST("render: stub fills the composition background") {
  evo::render::FontRegistry fonts;
  nlohmann::json doc = {{"compositions", {{{"background", {1, 0, 0, 1}}}}}};
  std::vector<uint8_t> px(4 * 4 * 4);
  evo::render::renderFrame(doc, 0, 4, 4, px.data(), 16, fonts);
  CHECK(px[0] == 255 && px[1] == 0 && px[2] == 0 && px[3] == 255);
}
