// Preview / export rendering (ADR-0008). CONTRACT — owned by the lead;
// implementation in engine/renderer/src (agent "Render core").
//
// Pipeline: document + time → DrawList (contours + paint + blend per layer)
// → software rasterizer → RGBA8 premultiplied, sRGB.
#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <string>
#include <vector>

#include <nlohmann/json.hpp>

#include "evo/scene.h"
#include "evo/time.h"

namespace evo::render {

using json = nlohmann::json;
using Rgba = std::array<double, 4>;  // straight (non-premultiplied) sRGB 0..1

/// Fonts registered by the app (evo_engine_register_font). Thread-safe after
/// registration; the renderer picks the closest weight/italic in a family and
/// falls back to the first registered font.
class FontRegistry {
 public:
  FontRegistry();
  ~FontRegistry();
  /// Copies the TTF/OTF bytes. Returns false if the data is not a usable font.
  bool add(const std::string& family, int weight, bool italic, const uint8_t* data, size_t size);
  bool empty() const;
  struct Impl;
  Impl& impl() const { return *impl_; }

 private:
  std::unique_ptr<Impl> impl_;
};

struct Settings {
  bool linear = false;   // project settings.compositing == "linear" (ADR-0007)
  bool background = true;  // fill with the composition background color first
};

/// Renders the main composition of `doc` (schema v1) at composition time `t`
/// into `out`: width×height pixels, RGBA8 premultiplied alpha, sRGB, rows
/// `stride` bytes apart. The composition is scaled uniformly to fit
/// width×height (letterboxed, centred), so the caller can render previews at
/// any resolution. Layer kinds without a renderer yet (video, image, audio,
/// adjustment) and effects/masks are skipped. Deterministic: same input →
/// same bytes on every platform with the same compiler options.
/// Throws std::invalid_argument on bad sizes; never throws on document
/// content (unknown values are ignored).
void renderFrame(const json& doc, Ticks t, int width, int height, uint8_t* out, size_t stride,
                 const FontRegistry& fonts, const Settings& settings = {});

/// Topmost layer whose painted area contains (x, y) in output pixels of a
/// renderFrame with the same width×height; empty string if none.
std::string hitTest(const json& doc, Ticks t, int width, int height, double x, double y,
                    const FontRegistry& fonts);

}  // namespace evo::render
