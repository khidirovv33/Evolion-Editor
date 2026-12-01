// Preview and playback (evolion_engine.h, ADR-0008).
// STUB from the contract commit; implemented by the "Android preview" agent:
// a render thread per project that rasterizes (evo::render::renderFrame) into
// the ANativeWindow on Android, woken by evo_project::previewWake and evo_seek.
#include "internal.h"

using namespace evo_api;

struct evo_preview {};

extern "C" {

EVO_API evo_status evo_preview_set_surface(evo_project*, void*, int32_t, int32_t) { return notImplemented("evo_preview_set_surface"); }
EVO_API evo_status evo_preview_set_quality(evo_project*, evo_preview_quality) { return notImplemented("evo_preview_set_quality"); }
EVO_API evo_status evo_preview_set_composition(evo_project*, const char*) { return notImplemented("evo_preview_set_composition"); }
EVO_API evo_status evo_preview_set_selection(evo_project*, const char*) { return notImplemented("evo_preview_set_selection"); }
EVO_API evo_status evo_preview_hit_test(evo_project*, float, float, char**) { return notImplemented("evo_preview_hit_test"); }
EVO_API evo_status evo_play(evo_project*) { return notImplemented("evo_play"); }
EVO_API evo_status evo_pause(evo_project*) { return notImplemented("evo_pause"); }
EVO_API evo_status evo_seek(evo_project*, evo_ticks, int32_t) { return notImplemented("evo_seek"); }
EVO_API evo_ticks evo_playhead(const evo_project*) { return 0; }

}  // extern "C"
