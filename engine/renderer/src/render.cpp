// STUB from the contract commit: fills the composition background so the
// API and platform code can be built against it. Replaced by the render-core
// implementation (ADR-0008).
#include "evo/render.h"

#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace evo::render {

struct FontRegistry::Impl {
  int count = 0;
};

FontRegistry::FontRegistry() : impl_(std::make_unique<Impl>()) {}
FontRegistry::~FontRegistry() = default;

bool FontRegistry::add(const std::string&, int, bool, const uint8_t* data, size_t size) {
  if (data == nullptr || size < 12) return false;
  ++impl_->count;
  return true;
}

bool FontRegistry::empty() const { return impl_->count == 0; }

void renderFrame(const json& doc, Ticks, int width, int height, uint8_t* out, size_t stride,
                 const FontRegistry&, const Settings& settings) {
  if (width <= 0 || height <= 0 || out == nullptr || stride < size_t(width) * 4) {
    throw std::invalid_argument("bad frame size");
  }
  std::array<uint8_t, 4> px{0, 0, 0, 255};
  if (settings.background) {
    const json* comps = doc.contains("compositions") ? &doc["compositions"] : nullptr;
    if (comps && comps->is_array() && !comps->empty()) {
      const json& bg = (*comps)[0].value("background", json::array({0, 0, 0, 1}));
      if (bg.is_array() && bg.size() == 4) {
        for (int i = 0; i < 4; ++i) {
          px[i] = uint8_t(std::lround(std::clamp(bg[i].get<double>(), 0.0, 1.0) * 255));
        }
      }
    }
  }
  for (int y = 0; y < height; ++y) {
    uint8_t* row = out + size_t(y) * stride;
    for (int x = 0; x < width; ++x) std::copy(px.begin(), px.end(), row + x * 4);
  }
}

std::string hitTest(const json&, Ticks, int, int, double, double, const FontRegistry&) { return {}; }

}  // namespace evo::render
