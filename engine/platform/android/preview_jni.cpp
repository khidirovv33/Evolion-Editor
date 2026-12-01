// JNI bridge: Kotlin (PreviewPlugin.kt) passes the SurfaceProducer's Surface
// for a project (ADR-0008). The engine acquires its own ANativeWindow
// reference in evo_preview_set_surface, so the local one is released here.
#include <android/log.h>
#include <android/native_window_jni.h>
#include <jni.h>

#include <cstdint>

#include "evolion_engine.h"

// Defined in engine/api/src/preview_api.cpp: evo_preview_set_surface, but a
// no-op (EVO_ERR_NOT_FOUND) once the project is closed, so a late surface
// callback from Kotlin never touches a freed project.
namespace evo_preview_internal {
evo_status setSurfaceIfAlive(evo_project* project, void* native_surface, int32_t width_px, int32_t height_px);
}

// The shared library is built with hidden visibility and --exclude-libs: the
// JNI entry point must be exported explicitly.
extern "C" __attribute__((visibility("default"))) __attribute__((used)) void
Java_com_evolion_editor_PreviewPlugin_nativeSetSurface(JNIEnv* env, jclass, jlong project, jobject surface,
                                                       jint width, jint height) {
  if (project == 0) return;
  ANativeWindow* window = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
  if (surface && !window) {
    __android_log_print(ANDROID_LOG_ERROR, "evolion_preview", "ANativeWindow_fromSurface returned null");
    return;
  }
  const evo_status s = evo_preview_internal::setSurfaceIfAlive(
      reinterpret_cast<evo_project*>(static_cast<intptr_t>(project)), window, window ? width : 0,
      window ? height : 0);
  if (s != EVO_OK) {
    __android_log_print(ANDROID_LOG_WARN, "evolion_preview", "evo_preview_set_surface: %d %s", int(s),
                        evo_last_error());
  }
  if (window) ANativeWindow_release(window);
}
