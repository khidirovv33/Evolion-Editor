// SP-0: native renderer that draws into a Flutter SurfaceProducer surface.
//
// Threads:
//   * JNI thread (platform)  -> sp0 surface attach/detach (nativeSetSurface)
//   * Dart isolate (FFI)      -> start/stop/layer count/benchmarks
//   * render thread (ours)    -> owns EGL + AChoreographer, draws on vsync
//
// The surface is a BufferQueue consumed by Flutter as an external texture, so
// frames go GPU -> compositor without any CPU pixel copy.

#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <android/choreographer.h>
#include <android/log.h>
#include <android/looper.h>
#include <android/native_window_jni.h>
#include <dlfcn.h>
#include <jni.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <mutex>
#include <thread>
#include <vector>

#include "dart_api_dl.h"

#define EXPORT extern "C" __attribute__((visibility("default"))) __attribute__((used))
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "evolion_sp0", __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "evolion_sp0", __VA_ARGS__)

namespace {

int64_t nowNs() {
  timespec ts{};
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return int64_t(ts.tv_sec) * 1'000'000'000 + ts.tv_nsec;
}

// ---------------------------------------------------------------- shaders

constexpr const char* kVs = R"(#version 300 es
layout(location = 0) in vec2 aPos;   // unit quad, -0.5..0.5
uniform mat3 uMvp;                   // layer px -> NDC
uniform vec2 uSize;
out vec2 vLocal;
void main() {
  vec2 p = aPos * uSize;
  vLocal = p;
  vec3 c = uMvp * vec3(p, 1.0);
  gl_Position = vec4(c.xy, 0.0, 1.0);
})";

// Rounded rectangle with a vertical gradient and analytic anti-aliasing:
// roughly the per-pixel cost of a real shape layer.
constexpr const char* kFs = R"(#version 300 es
precision mediump float;
in vec2 vLocal;
uniform vec2 uSize;
uniform vec4 uColorA;
uniform vec4 uColorB;
uniform float uRadius;
out vec4 oColor;
void main() {
  vec2 h = uSize * 0.5 - vec2(uRadius);
  vec2 d = abs(vLocal) - h;
  float dist = length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - uRadius;
  float aa = clamp(0.5 - dist, 0.0, 1.0);
  float g = vLocal.y / uSize.y + 0.5;
  vec4 c = mix(uColorA, uColorB, g);
  oColor = vec4(c.rgb * c.a * aa, c.a * aa);   // premultiplied
})";

GLuint compile(GLenum type, const char* src) {
  GLuint s = glCreateShader(type);
  glShaderSource(s, 1, &src, nullptr);
  glCompileShader(s);
  GLint ok = 0;
  glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
  if (!ok) {
    char log[1024];
    glGetShaderInfoLog(s, sizeof log, nullptr, log);
    LOGE("shader compile failed: %s", log);
  }
  return s;
}

// Column-major 3x3 for glUniformMatrix3fv.
using Mat3 = std::array<float, 9>;

Mat3 mul(const Mat3& a, const Mat3& b) {
  Mat3 r{};
  for (int c = 0; c < 3; ++c)
    for (int rr = 0; rr < 3; ++rr)
      r[c * 3 + rr] = a[0 * 3 + rr] * b[c * 3 + 0] + a[1 * 3 + rr] * b[c * 3 + 1] +
                      a[2 * 3 + rr] * b[c * 3 + 2];
  return r;
}
Mat3 translate(float x, float y) { return {1, 0, 0, 0, 1, 0, x, y, 1}; }
Mat3 scale(float x, float y) { return {x, 0, 0, 0, y, 0, 0, 0, 1}; }
Mat3 rotate(float rad) {
  float c = std::cos(rad), s = std::sin(rad);
  return {c, s, 0, -s, c, 0, 0, 0, 1};
}

// ---------------------------------------------------------------- state

struct Stats {
  std::vector<double> cpuMs;  // per-frame render+swap CPU time
  int frames = 0;
  int missed = 0;
  int64_t windowStart = 0;
};

struct Renderer {
  std::mutex mu;
  ANativeWindow* pendingWindow = nullptr;  // guarded by mu
  bool windowChanged = false;              // guarded by mu
  int width = 0, height = 0;               // guarded by mu

  std::atomic<bool> running{false};
  std::atomic<int> layers{40};
  std::atomic<int64_t> dartPort{0};
  std::atomic<int64_t> totalFrames{0};
  std::thread thread;
  ALooper* looper = nullptr;

  // Render-thread only.
  EGLDisplay display = EGL_NO_DISPLAY;
  EGLContext context = EGL_NO_CONTEXT;
  EGLConfig config = nullptr;
  EGLSurface surface = EGL_NO_SURFACE;
  ANativeWindow* window = nullptr;
  int surfW = 0, surfH = 0;
  GLuint program = 0, vbo = 0, vao = 0;
  GLint uMvp = -1, uSize = -1, uColorA = -1, uColorB = -1, uRadius = -1;
  int64_t startNs = 0, lastVsync = 0, vsyncPeriod = 16'666'667;
  Stats stats;
};

Renderer g;

bool initEgl() {
  g.display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
  if (!eglInitialize(g.display, nullptr, nullptr)) return false;
  const EGLint attrs[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
                          EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8,
                          EGL_NONE};
  EGLint n = 0;
  if (!eglChooseConfig(g.display, attrs, &g.config, 1, &n) || n == 0) return false;
  const EGLint ctx[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
  g.context = eglCreateContext(g.display, g.config, EGL_NO_CONTEXT, ctx);
  return g.context != EGL_NO_CONTEXT;
}

void initGl() {
  g.program = glCreateProgram();
  glAttachShader(g.program, compile(GL_VERTEX_SHADER, kVs));
  glAttachShader(g.program, compile(GL_FRAGMENT_SHADER, kFs));
  glLinkProgram(g.program);
  g.uMvp = glGetUniformLocation(g.program, "uMvp");
  g.uSize = glGetUniformLocation(g.program, "uSize");
  g.uColorA = glGetUniformLocation(g.program, "uColorA");
  g.uColorB = glGetUniformLocation(g.program, "uColorB");
  g.uRadius = glGetUniformLocation(g.program, "uRadius");
  const float quad[] = {-0.5f, -0.5f, 0.5f, -0.5f, -0.5f, 0.5f, 0.5f, 0.5f};
  glGenVertexArrays(1, &g.vao);
  glBindVertexArray(g.vao);
  glGenBuffers(1, &g.vbo);
  glBindBuffer(GL_ARRAY_BUFFER, g.vbo);
  glBufferData(GL_ARRAY_BUFFER, sizeof quad, quad, GL_STATIC_DRAW);
  glEnableVertexAttribArray(0);
  glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
}

void destroySurface() {
  if (g.surface != EGL_NO_SURFACE) {
    eglMakeCurrent(g.display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    eglDestroySurface(g.display, g.surface);
    g.surface = EGL_NO_SURFACE;
  }
  if (g.window) {
    ANativeWindow_release(g.window);
    g.window = nullptr;
  }
}

/// Applies a surface handed over from the platform thread.
void syncWindow() {
  ANativeWindow* incoming = nullptr;
  int w = 0, h = 0;
  {
    std::lock_guard<std::mutex> lock(g.mu);
    if (!g.windowChanged) return;
    g.windowChanged = false;
    incoming = g.pendingWindow;  // ownership moves to the render thread
    g.pendingWindow = nullptr;
    w = g.width;
    h = g.height;
  }
  destroySurface();
  if (!incoming) return;
  if (g.display == EGL_NO_DISPLAY && !initEgl()) {
    LOGE("EGL init failed");
    ANativeWindow_release(incoming);
    return;
  }
  g.window = incoming;
  g.surface = eglCreateWindowSurface(g.display, g.config, g.window, nullptr);
  if (g.surface == EGL_NO_SURFACE || !eglMakeCurrent(g.display, g.surface, g.surface, g.context)) {
    LOGE("EGL surface failed: 0x%x", eglGetError());
    destroySurface();
    return;
  }
  // Pacing comes from AChoreographer, not from swap blocking.
  eglSwapInterval(g.display, 0);
  if (!g.program) initGl();
  g.surfW = w;
  g.surfH = h;
  LOGI("surface attached %dx%d", w, h);
}

void drawRect(const Mat3& mvp, float w, float h, float radius, const float* a, const float* b) {
  glUniformMatrix3fv(g.uMvp, 1, GL_FALSE, mvp.data());
  glUniform2f(g.uSize, w, h);
  glUniform1f(g.uRadius, radius);
  glUniform4fv(g.uColorA, 1, a);
  glUniform4fv(g.uColorB, 1, b);
  glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
}

void drawScene(double t) {
  const float W = float(g.surfW), H = float(g.surfH);
  glViewport(0, 0, g.surfW, g.surfH);
  glClearColor(0.063f, 0.086f, 0.098f, 1.f);  // Evolion graphite
  glClear(GL_COLOR_BUFFER_BIT);
  glEnable(GL_BLEND);
  glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
  glUseProgram(g.program);
  glBindVertexArray(g.vao);

  // Project px (origin top-left) -> NDC.
  const Mat3 toNdc = mul(translate(-1.f, 1.f), scale(2.f / W, -2.f / H));

  const float bgA[] = {0.063f, 0.086f, 0.098f, 1.f};
  const float bgB[] = {0.07f, 0.23f, 0.27f, 1.f};
  drawRect(mul(toNdc, translate(W / 2, H / 2)), W, H, 0.f, bgA, bgB);

  const int n = g.layers.load();
  const float unit = W / 1080.f;
  for (int i = 0; i < n; ++i) {
    const double k = double(i) / std::max(1, n);
    const float x = W * (0.5f + 0.38f * float(std::sin(t * (0.3 + 0.7 * k) + i * 1.7)));
    const float y = H * (0.5f + 0.40f * float(std::cos(t * (0.4 + 0.5 * k) + i * 0.9)));
    const float rot = float(t * (0.5 + k) + i);
    const float s = 0.6f + 0.4f * float(std::sin(t * 1.3 + i));
    const float size = (90.f + 140.f * float(k)) * unit;
    const Mat3 m = mul(toNdc, mul(translate(x, y), mul(rotate(rot), scale(s, s))));
    const float a[] = {0.333f, 0.78f, 0.71f, 0.85f};                         // teal
    const float b[] = {0.141f + 0.3f * float(k), 0.863f - 0.4f * float(k), 0.773f, 0.85f};
    drawRect(m, size, size * 0.62f, 18.f * unit, a, b);
  }
}

void postStats(int64_t now) {
  Stats& s = g.stats;
  const double secs = double(now - s.windowStart) / 1e9;
  if (secs < 1.0) return;
  std::vector<double> sorted = s.cpuMs;
  std::sort(sorted.begin(), sorted.end());
  double avg = 0;
  for (double v : sorted) avg += v;
  avg = sorted.empty() ? 0 : avg / double(sorted.size());
  const double p95 = sorted.empty() ? 0 : sorted[size_t(double(sorted.size() - 1) * 0.95)];

  const int64_t port = g.dartPort.load();
  if (port != 0) {
    double values[] = {double(s.frames) / secs, avg, p95, double(s.missed), double(g.layers.load()),
                       double(g.surfW), double(g.surfH), double(g.totalFrames.load()),
                       double(g.vsyncPeriod) / 1e6};
    Dart_CObject obj{};
    obj.type = Dart_CObject_kTypedData;
    obj.value.as_typed_data.type = Dart_TypedData_kFloat64;
    obj.value.as_typed_data.length = sizeof values;
    obj.value.as_typed_data.values = reinterpret_cast<uint8_t*>(values);
    Dart_PostCObject_DL(port, &obj);
  }
  s = Stats{};
  s.windowStart = now;
}

void onFrame(int64_t vsyncNs, void*);

// AChoreographer_postFrameCallback64 exists from API 29; minSdk is 26, so it is
// resolved at runtime with a fallback to the older (long-based) callback.
using PostFrame64 = void (*)(AChoreographer*, void (*)(int64_t, void*), void*);
using PostFrame = void (*)(AChoreographer*, void (*)(long, void*), void*);

void scheduleNext() {
  if (!g.running.load()) return;
  static const auto post64 =
      reinterpret_cast<PostFrame64>(dlsym(RTLD_DEFAULT, "AChoreographer_postFrameCallback64"));
  static const auto post =
      reinterpret_cast<PostFrame>(dlsym(RTLD_DEFAULT, "AChoreographer_postFrameCallback"));
  AChoreographer* ch = AChoreographer_getInstance();
  if (post64) {
    post64(ch, [](int64_t t, void* d) { onFrame(t, d); }, nullptr);
  } else if (post) {
    post(ch, [](long t, void* d) { onFrame(int64_t(t), d); }, nullptr);
  } else {
    LOGE("AChoreographer frame callbacks unavailable");
  }
}

void onFrame(int64_t vsyncNs, void*) {
  const int64_t begin = nowNs();
  syncWindow();

  if (g.lastVsync != 0) {
    const int64_t dt = vsyncNs - g.lastVsync;
    // Learn the display period from the smallest interval seen.
    if (dt > 4'000'000 && dt < g.vsyncPeriod) g.vsyncPeriod = dt;
    if (dt > g.vsyncPeriod * 3 / 2) g.stats.missed += int(dt / g.vsyncPeriod) - 1;
  }
  g.lastVsync = vsyncNs;

  if (g.surface != EGL_NO_SURFACE) {
    drawScene(double(vsyncNs - g.startNs) / 1e9);
    if (!eglSwapBuffers(g.display, g.surface)) {
      LOGE("eglSwapBuffers failed: 0x%x", eglGetError());
    }
    g.stats.cpuMs.push_back(double(nowNs() - begin) / 1e6);
    g.stats.frames++;
    g.totalFrames++;
  }
  postStats(nowNs());
  scheduleNext();
}

void renderThread() {
  g.looper = ALooper_prepare(ALOOPER_PREPARE_ALLOW_NON_CALLBACKS);
  ALooper_acquire(g.looper);
  g.startNs = nowNs();
  g.lastVsync = 0;
  g.stats = Stats{};
  g.stats.windowStart = nowNs();
  scheduleNext();
  while (g.running.load()) {
    ALooper_pollOnce(250, nullptr, nullptr, nullptr);
  }
  // Keep the platform window for the next start unless a newer one arrived.
  {
    std::lock_guard<std::mutex> lock(g.mu);
    if (g.window && !g.windowChanged) {
      ANativeWindow_acquire(g.window);
      g.pendingWindow = g.window;
      g.width = g.surfW;
      g.height = g.surfH;
    }
  }
  destroySurface();
  if (g.display != EGL_NO_DISPLAY) {
    if (g.program) {
      eglMakeCurrent(g.display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    }
    eglDestroyContext(g.display, g.context);
    eglTerminate(g.display);
    g.display = EGL_NO_DISPLAY;
    g.context = EGL_NO_CONTEXT;
    g.program = 0;
  }
  ALooper_release(g.looper);
  g.looper = nullptr;
}

}  // namespace

// ------------------------------------------------------------------ JNI

extern "C" JNIEXPORT void JNICALL
Java_com_evolion_spike_sp0_1ffi_1texture_NativeBridge_nativeSetSurface(JNIEnv* env, jclass,
                                                                        jobject surface, jint w,
                                                                        jint h) {
  ANativeWindow* win = surface ? ANativeWindow_fromSurface(env, surface) : nullptr;
  std::lock_guard<std::mutex> lock(g.mu);
  if (g.pendingWindow) ANativeWindow_release(g.pendingWindow);
  g.pendingWindow = win;
  g.width = w;
  g.height = h;
  g.windowChanged = true;
  // If the render thread is not running, it picks the window up on start.
}

// ------------------------------------------------------------------ FFI

EXPORT intptr_t sp0_init_dart_api(void* data) { return Dart_InitializeApiDL(data); }

EXPORT void sp0_start(int64_t port) {
  g.dartPort = port;
  if (g.running.exchange(true)) return;
  {
    // Re-apply the current window on (re)start.
    std::lock_guard<std::mutex> lock(g.mu);
    if (g.pendingWindow) g.windowChanged = true;
  }
  g.thread = std::thread(renderThread);
}

EXPORT void sp0_stop() {
  if (!g.running.exchange(false)) return;
  if (g.looper) ALooper_wake(g.looper);
  if (g.thread.joinable()) g.thread.join();
}

EXPORT void sp0_set_layers(int32_t n) { g.layers = std::clamp(n, 0, 2000); }

/// Trivial call used to measure Dart -> C FFI overhead.
EXPORT int32_t sp0_noop(int32_t x) { return x + 1; }

EXPORT int64_t sp0_total_frames() { return g.totalFrames.load(); }
