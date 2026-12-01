// Preview and playback (evolion_engine.h, ADR-0008).
//
// One evo_preview per project, created on the first preview call. On Android
// it owns a render thread (started with the first surface) that rasterizes the
// document with evo::render::renderFrame straight into the ANativeWindow of a
// Flutter SurfaceProducer (ANativeWindow_lock / unlockAndPost).
//
// Locks and the only nestings allowed (outer → inner):
//   gAliveMu  registry of live previews      → p->mu, → windowMu (JNI entry)
//   windowMu  the attached window             → m (set_surface swaps the window)
//   p->mu     the project                     → m (contentChanged → previewWake, playhead)
//   m         preview state: shown time, quality, surface size, wake flag (innermost)
// p->mu is never held while taking gAliveMu or windowMu. The render thread
// takes m, then p->mu, then windowMu, each alone and never nested, so it
// cannot deadlock with callers; a detach waits at most for one frame.
//
// Coalescing: wakes set one flag; the thread always renders the latest state
// (document version, shown time, size, quality) and never queues frames.
#include <cstring>
#include <algorithm>
#include <condition_variable>
#include <cstdio>
#include <mutex>
#include <thread>
#include <unordered_set>

#include "internal.h"

#if defined(__ANDROID__)
#include <android/log.h>
#include <android/native_window.h>
#define EVO_PREVIEW_LOG(...) __android_log_print(ANDROID_LOG_ERROR, "evolion_preview", __VA_ARGS__)
#else
#define EVO_PREVIEW_LOG(...) std::fprintf(stderr, "evolion_preview: " __VA_ARGS__)
#endif

using namespace evo_api;

namespace {

/// Every live evo_preview, so the JNI bridge can ignore calls for a project
/// that was closed while Kotlin still held its address (see preview_jni.cpp).
std::mutex gAliveMu;
std::unordered_set<const evo_project*> gAlive;

#if defined(__ANDROID__)
int scaledSide(int side, evo_preview_quality q) {
  switch (q) {
    // AUTO renders at the surface size: the app picks the buffer size, so the
    // window buffer always matches the SurfaceProducer size (no reliance on
    // the compositor scaling a smaller buffer, ADR-0008). HALF/QUARTER shrink
    // the buffer and are unverified on devices.
    case EVO_QUALITY_AUTO:
    case EVO_QUALITY_FULL:
      return side;
    case EVO_QUALITY_QUARTER:
      return std::max(1, side / 4);
    case EVO_QUALITY_HALF:
    default:
      return std::max(1, side / 2);
  }
}
#endif

}  // namespace

struct evo_preview {
  explicit evo_preview(evo_project* p) : project(p) {}

  ~evo_preview() {
    {
      std::lock_guard<std::mutex> lock(gAliveMu);
      gAlive.erase(project);
    }
    {
      std::lock_guard<std::mutex> lock(m);
      stopping = true;
    }
    cv.notify_all();
    if (thread.joinable()) thread.join();
#if defined(__ANDROID__)
    if (window) ANativeWindow_release(window);
#endif
  }

  void wake() {
    {
      std::lock_guard<std::mutex> lock(m);
      pending = true;
    }
    cv.notify_one();
  }

  evo_project* const project;

  // Guarded by m.
  std::mutex m;
  std::condition_variable cv;
  bool stopping = false;
  bool pending = true;
  evo_ticks shownT = 0;
  evo_preview_quality quality = EVO_QUALITY_AUTO;
  int surfaceW = 0, surfaceH = 0;  // last non-null surface size (hit test coordinates)
  uint64_t windowGeneration = 0;   // bumped on every attach: the new window is always drawn

  // The attached window. Written with windowMu and m held; read with either.
  std::mutex windowMu;
#if defined(__ANDROID__)
  ANativeWindow* window = nullptr;
#else
  void* window = nullptr;
#endif

  std::thread thread;

#if defined(__ANDROID__)
  void run();
#endif
};

#if defined(__ANDROID__)

void evo_preview::run() {
  struct Key {
    uint64_t version = ~0ull, generation = ~0ull;
    evo_ticks t = -1;
    int w = 0, h = 0;
    bool operator==(const Key&) const = default;
  } last;
  int geometryW = 0, geometryH = 0;
  uint64_t geometryGeneration = ~0ull;

  for (;;) {
    Key key;
    {
      std::unique_lock<std::mutex> lock(m);
      cv.wait(lock, [&] { return stopping || (pending && window != nullptr); });
      if (stopping) return;
      pending = false;
      key.t = shownT;
      key.generation = windowGeneration;
      key.w = scaledSide(surfaceW, quality);
      key.h = scaledSide(surfaceH, quality);
    }
    try {
      json doc;
      {
        std::lock_guard<std::mutex> lock(project->mu);
        key.version = project->version.load();
        if (key == last) continue;  // nothing visible changed
        doc = project->project.document();  // snapshot: render without the project lock
      }
      std::lock_guard<std::mutex> wlock(windowMu);
      if (!window) continue;  // detached meanwhile; the next attach wakes us again
      if (geometryGeneration != key.generation || geometryW != key.w || geometryH != key.h) {
        const int r = ANativeWindow_setBuffersGeometry(window, key.w, key.h, WINDOW_FORMAT_RGBA_8888);
        if (r != 0) {
          EVO_PREVIEW_LOG("setBuffersGeometry(%d, %d) failed: %d", key.w, key.h, r);
          continue;
        }
        geometryGeneration = key.generation;
        geometryW = key.w;
        geometryH = key.h;
      }
      ANativeWindow_Buffer buffer{};
      const int r = ANativeWindow_lock(window, &buffer, nullptr);
      if (r != 0) {
        // The consumer may be gone (surface being destroyed): wait for the next attach.
        EVO_PREVIEW_LOG("ANativeWindow_lock failed: %d", r);
        continue;
      }
      bool drawn = false;
      try {
        if (buffer.format != WINDOW_FORMAT_RGBA_8888 && buffer.format != WINDOW_FORMAT_RGBX_8888) {
          EVO_PREVIEW_LOG("unexpected window format %d", buffer.format);
        } else if (buffer.width > 0 && buffer.height > 0 && buffer.stride >= buffer.width) {
          evo::render::renderFrame(doc, key.t, buffer.width, buffer.height, static_cast<uint8_t*>(buffer.bits),
                                   size_t(buffer.stride) * 4, project->engine->fonts, renderSettingsOf(doc));
          drawn = true;
        }
      } catch (const std::exception& e) {
        EVO_PREVIEW_LOG("render failed: %s", e.what());
      } catch (...) {
        EVO_PREVIEW_LOG("render failed");
      }
      if (!drawn && buffer.bits && buffer.height > 0 && buffer.stride > 0) {
        // Never post a buffer we didn't draw (stale or uninitialised memory).
        std::memset(buffer.bits, 0, size_t(buffer.stride) * 4 * size_t(buffer.height));
      }
      ANativeWindow_unlockAndPost(window);
      if (drawn) last = key;  // a failed frame is retried on the next wake
    } catch (const std::exception& e) {
      EVO_PREVIEW_LOG("preview frame failed: %s", e.what());
    } catch (...) {
      EVO_PREVIEW_LOG("preview frame failed");
    }
  }
}

#endif  // __ANDROID__

namespace {

/// The project's preview, created on first use. Takes p->mu briefly: never
/// call it with p->mu held.
evo_preview& previewOf(evo_project* p) {
  std::unique_lock<std::mutex> lock(p->mu);
  if (p->preview) return *p->preview;
  if (p->closing) throw evo::OpError("project is closing");
  {
    auto preview = std::make_shared<evo_preview>(p);
    std::weak_ptr<evo_preview> weak = preview;
    // Called by contentChanged() with p->mu held: only takes the preview's own lock.
    p->previewWake = [weak] {
      if (auto pv = weak.lock()) pv->wake();
    };
    p->preview = std::move(preview);
  }
  evo_preview& pv = *p->preview;
  lock.unlock();  // gAliveMu is never taken under p->mu (the JNI path nests them the other way)
  std::lock_guard<std::mutex> alive(gAliveMu);
  std::lock_guard<std::mutex> relock(p->mu);  // order gAliveMu → p->mu, as in the JNI path
  if (!p->closing) gAlive.insert(p);
  return pv;
}

}  // namespace

void evoPreviewProjectClosing(evo_project* project) {
  std::lock_guard<std::mutex> alive(gAliveMu);  // waits for a JNI call in flight
  gAlive.erase(project);
  std::lock_guard<std::mutex> lock(project->mu);
  project->closing = true;  // previewOf must not create a preview any more
}

namespace evo_preview_internal {

/// For the JNI bridge: evo_preview_set_surface, but only while the project's
/// preview is alive (project not closed). Returns EVO_ERR_NOT_FOUND otherwise.
evo_status setSurfaceIfAlive(evo_project* project, void* native_surface, int32_t width_px, int32_t height_px) {
  std::lock_guard<std::mutex> lock(gAliveMu);
  if (!gAlive.count(project)) return fail(EVO_ERR_NOT_FOUND, "project is closed or has no preview");
  return evo_preview_set_surface(project, native_surface, width_px, height_px);
}

}  // namespace evo_preview_internal

extern "C" {

EVO_API evo_status evo_preview_set_surface(evo_project* project, void* native_surface, int32_t width_px,
                                           int32_t height_px) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
#if !defined(__ANDROID__)
  if (native_surface) {
    return fail(EVO_ERR_UNSUPPORTED_MEDIA, "preview surfaces are Android only in step 06 (ADR-0008)");
  }
  (void)width_px;
  (void)height_px;
  return EVO_OK;
#else
  if (native_surface && (width_px <= 0 || height_px <= 0 || width_px > 8192 || height_px > 8192)) {
    return fail(EVO_ERR_INVALID_ARGUMENT, "bad surface size");
  }
  return guard([&] {
    evo_preview& pv = previewOf(project);
    auto* next = static_cast<ANativeWindow*>(native_surface);
    if (next) ANativeWindow_acquire(next);
    ANativeWindow* old = nullptr;
    {
      // Waits for a frame in flight on the old window: after a detach returns
      // the engine never touches that surface again.
      std::lock_guard<std::mutex> wlock(pv.windowMu);
      std::lock_guard<std::mutex> lock(pv.m);
      old = pv.window;
      pv.window = next;
      if (next) {
        pv.surfaceW = width_px;
        pv.surfaceH = height_px;
        ++pv.windowGeneration;
        pv.pending = true;
        if (!pv.thread.joinable()) pv.thread = std::thread([&pv] { pv.run(); });
      }
    }
    pv.cv.notify_one();
    if (old) ANativeWindow_release(old);
    return EVO_OK;
  });
#endif
}

EVO_API evo_status evo_preview_set_quality(evo_project* project, evo_preview_quality quality) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  if (quality < EVO_QUALITY_AUTO || quality > EVO_QUALITY_QUARTER) {
    return fail(EVO_ERR_INVALID_ARGUMENT, "unknown preview quality");
  }
  return guard([&] {
    evo_preview& pv = previewOf(project);
    {
      std::lock_guard<std::mutex> lock(pv.m);
      pv.quality = quality;
      pv.pending = true;
    }
    pv.cv.notify_one();
    return EVO_OK;
  });
}

EVO_API evo_status evo_preview_set_composition(evo_project*, const char*) {
  return notImplemented("evo_preview_set_composition");
}

EVO_API evo_status evo_preview_set_selection(evo_project*, const char*) {
  return notImplemented("evo_preview_set_selection");
}

EVO_API evo_status evo_preview_hit_test(evo_project* project, float x, float y, char** out_layer_id) {
  if (!project || !out_layer_id) return fail(EVO_ERR_INVALID_ARGUMENT, "project and out_layer_id are required");
  return guard([&] {
    evo_preview& pv = previewOf(project);
    int w = 0, h = 0;
    evo_ticks t = 0;
    {
      std::lock_guard<std::mutex> lock(pv.m);
      w = pv.surfaceW;
      h = pv.surfaceH;
      t = pv.shownT;
    }
    if (w <= 0 || h <= 0) return fail(EVO_ERR_INVALID_OPERATION, "no preview surface has been attached");
    if (!(x >= 0 && y >= 0 && x < float(w) && y < float(h))) {  // also rejects NaN
      setOut(out_layer_id, "");
      return EVO_OK;
    }
    json doc;
    {
      std::lock_guard<std::mutex> lock(project->mu);
      doc = project->project.document();
    }
    setOut(out_layer_id, evo::render::hitTest(doc, t, w, h, x, y, project->engine->fonts));
    return EVO_OK;
  });
}

EVO_API evo_status evo_play(evo_project*) { return notImplemented("evo_play"); }
EVO_API evo_status evo_pause(evo_project*) { return notImplemented("evo_pause"); }

EVO_API evo_status evo_seek(evo_project* project, evo_ticks time, int32_t /*exact: no decoders yet*/) {
  if (!project) return fail(EVO_ERR_INVALID_ARGUMENT, "project is null");
  return guard([&] {
    evo_preview& pv = previewOf(project);
    {
      std::lock_guard<std::mutex> lock(pv.m);
      pv.shownT = time;
      pv.pending = true;
    }
    pv.cv.notify_one();
    return EVO_OK;
  });
}

EVO_API evo_ticks evo_playhead(const evo_project* project) {
  if (!project) return 0;
  auto* p = const_cast<evo_project*>(project);
  std::lock_guard<std::mutex> lock(p->mu);  // order p->mu → m, as in contentChanged()
  if (!p->preview) return 0;
  std::lock_guard<std::mutex> plock(p->preview->m);
  return p->preview->shownT;
}

}  // extern "C"
