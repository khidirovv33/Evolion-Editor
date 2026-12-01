// Fonts and offscreen rendering (evolion_engine.h, ADR-0008).
#include <string>

#include "internal.h"

using namespace evo_api;

extern "C" {

EVO_API evo_status evo_engine_register_font(evo_engine* engine, const char* family, int32_t weight,
                                            int32_t italic, const uint8_t* data, size_t size) {
  if (!engine || !family || !data || size == 0) {
    return fail(EVO_ERR_INVALID_ARGUMENT, "engine, family and data are required");
  }
  if (weight < 100 || weight > 900) return fail(EVO_ERR_INVALID_ARGUMENT, "weight must be 100..900");
  return guard([&] {
    if (!engine->fonts.add(family, weight, italic != 0, data, size)) {
      return fail(EVO_ERR_INVALID_ARGUMENT, "not a usable TrueType/OpenType font");
    }
    return EVO_OK;
  });
}

EVO_API evo_status evo_render_frame(const evo_project* project, evo_ticks t, int32_t width,
                                    int32_t height, uint8_t* out_rgba, size_t stride) {
  if (!project || !out_rgba) return fail(EVO_ERR_INVALID_ARGUMENT, "project and out_rgba are required");
  if (width <= 0 || height <= 0 || width > 8192 || height > 8192 || stride < size_t(width) * 4) {
    return fail(EVO_ERR_INVALID_ARGUMENT, "bad frame size or stride");
  }
  return guard([&] {
    auto* p = const_cast<evo_project*>(project);
    json doc;
    {
      std::lock_guard<std::mutex> lock(p->mu);
      doc = p->project.document();  // snapshot: render without holding the lock
    }
    evo::render::Settings settings;
    settings.linear = doc.value("settings", json::object()).value("compositing", "gamma") == "linear";
    evo::render::renderFrame(doc, t, width, height, out_rgba, stride, p->engine->fonts, settings);
    return EVO_OK;
  });
}

}  // extern "C"
