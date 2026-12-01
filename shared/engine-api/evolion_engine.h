/*
 * Evolion engine C API — draft v1 (docs/architecture/ARCHITECTURE.md §3, ADR-0005).
 *
 * One header for Dart (ffigen), Kotlin (JNI) and Swift. Conventions:
 *   - Every function that can fail returns evo_status; details: evo_last_error().
 *   - Strings are UTF-8, NUL-terminated. Strings returned through `char** out`
 *     are owned by the caller and must be released with evo_free().
 *   - Time is evo_ticks: 1 tick = 1/705 600 000 s (ADR-0002).
 *   - Operations and transactions are JSON in the PROJECT_MODEL §9 format.
 *   - Project calls are thread-safe; they execute on the engine's model thread
 *     and return when the change is applied (ADR-0006). Long work is async:
 *     the call returns an evo_task_id, the result arrives as an event.
 *   - No C++ exceptions cross this boundary.
 */
#ifndef EVOLION_ENGINE_H
#define EVOLION_ENGINE_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define EVO_API __declspec(dllexport)
#else
#define EVO_API __attribute__((visibility("default")))
#endif

#define EVO_API_VERSION 1
#define EVO_TICKS_PER_SECOND 705600000LL

typedef int64_t evo_ticks;
typedef int64_t evo_task_id;
typedef int64_t evo_buffer_id;

typedef struct evo_engine evo_engine;
typedef struct evo_project evo_project;

typedef enum evo_status {
  EVO_OK = 0,
  EVO_ERR_INVALID_ARGUMENT = 1, /* bad pointer, malformed JSON */
  EVO_ERR_NOT_FOUND = 2,        /* unknown id, missing file */
  EVO_ERR_INVALID_OPERATION = 3,/* rejected by validation; project unchanged */
  EVO_ERR_IO = 4,               /* storage error */
  EVO_ERR_UNSUPPORTED_MEDIA = 5,/* format/codec not available on this device */
  EVO_ERR_BUSY = 6,             /* e.g. gesture already open */
  EVO_ERR_VERSION = 7,          /* project newer than the engine: read-only */
  EVO_ERR_INTERNAL = 99
} evo_status;

/* ------------------------------------------------------------------ engine */

EVO_API uint32_t evo_api_version(void);

/* Message for the last error on the calling thread; valid until the next call. */
EVO_API const char* evo_last_error(void);

/* Releases memory returned through `char** out` / buffer metadata. */
EVO_API void evo_free(void* ptr);

typedef struct evo_engine_config {
  uint32_t struct_size;          /* sizeof(evo_engine_config) — for evolution */
  const char* cache_dir;         /* thumbnails, waveforms, proxies */
  const char* projects_dir;      /* where project packages live */
  int32_t device_class;          /* 0 auto, 1 budget, 2 mid, 3 flagship (memory limits) */
  int32_t log_level;             /* 0 errors … 3 debug; no user data is logged */
} evo_engine_config;

EVO_API evo_status evo_engine_create(const evo_engine_config* config, evo_engine** out_engine);
EVO_API void evo_engine_destroy(evo_engine* engine);

/* ------------------------------------------------------------------ events */

typedef enum evo_event_type {
  EVO_EVENT_PROJECT_CHANGED = 1, /* {"revision":N,"ids":[...],"label":"..."} */
  EVO_EVENT_PLAYHEAD = 2,        /* {"t":ticks,"frame":n} — once per displayed frame */
  EVO_EVENT_PLAYBACK = 3,        /* {"state":"playing"|"paused"|"ended"} */
  EVO_EVENT_TASK_PROGRESS = 4,   /* {"task":id,"progress":0..1} */
  EVO_EVENT_TASK_DONE = 5,       /* {"task":id,"result":{...}} */
  EVO_EVENT_TASK_FAILED = 6,     /* {"task":id,"status":n,"message":"..."} */
  EVO_EVENT_MEDIA_MISSING = 7,   /* {"assets":[ids]} after open */
  EVO_EVENT_PREVIEW_STATS = 8    /* {"fps":..,"dropped":..,"heavy":[ranges]} */
} evo_event_type;

/* Native callers (Kotlin/Swift): callback on an engine thread; `json` valid during the call. */
typedef void (*evo_event_callback)(void* user_data, int32_t type, const char* json);
EVO_API evo_status evo_set_event_callback(evo_engine* engine, evo_event_callback callback, void* user_data);

/* Dart: initialise the Dart API DL once, then events are posted to a ReceivePort
 * as [type, json] (Dart_PostCObject, SP-0). */
EVO_API intptr_t evo_dart_init_api(void* initialize_api_dl_data);
EVO_API evo_status evo_set_dart_port(evo_engine* engine, int64_t send_port);

/* ----------------------------------------------------------------- projects */

/* Creates a package in projects_dir. settings_json: {"name","width","height","frameRate":{num,den},...} */
EVO_API evo_status evo_project_create(evo_engine* engine, const char* settings_json, evo_project** out_project);

/* Opens a package (snapshot + journal recovery, PROJECT_MODEL §8.3).
 * out_report_json (optional): {"usedBackup":bool,"replayed":n,"droppedTail":bool,"migratedFrom":v} */
EVO_API evo_status evo_project_open(evo_engine* engine, const char* package_path, evo_project** out_project,
                                    char** out_report_json);

/* Writes a snapshot and releases the project. */
EVO_API void evo_project_close(evo_project* project);

/* Forces a snapshot now (app goes to background). */
EVO_API evo_status evo_project_save(evo_project* project);

EVO_API int64_t evo_project_revision(const evo_project* project);

/* JSON of one object (layer, asset, composition, marker…) or of the whole project when object_id is NULL. */
EVO_API evo_status evo_project_get_json(const evo_project* project, const char* object_id, char** out_json);

/* Evaluates every layer of the main composition at composition time t (PROJECT_MODEL §9.2):
 * {"t":t,"layers":{"<id>":{"active","local","anchor","position","scale","rotation","opacity","world","color"?}}} */
EVO_API evo_status evo_project_evaluate(const evo_project* project, evo_ticks t, char** out_json);

/* Lists projects in projects_dir: [{"path","name","modifiedAt","duration","width","height","fps"}]. */
EVO_API evo_status evo_list_projects(evo_engine* engine, char** out_json);

/* ------------------------------------------------------- operations / undo */

/* Applies {"label":"...","ops":[...]} atomically; journals it; one undo step.
 * out_inverse_json (optional) receives the inverse transaction. */
EVO_API evo_status evo_apply_tx(evo_project* project, const char* tx_json, char** out_inverse_json);

/* Gestures: many live ops (dragging) become ONE undo step and ONE journal entry. */
EVO_API evo_status evo_gesture_begin(evo_project* project, const char* label);
EVO_API evo_status evo_gesture_apply(evo_project* project, const char* op_json);
EVO_API evo_status evo_gesture_end(evo_project* project, int32_t commit /* 0 = roll back */);

EVO_API int32_t evo_can_undo(const evo_project* project);
EVO_API int32_t evo_can_redo(const evo_project* project);
/* out_label (optional): label of the undone/redone transaction, for the "Отменено: …" toast. */
EVO_API evo_status evo_undo(evo_project* project, char** out_label);
EVO_API evo_status evo_redo(evo_project* project, char** out_label);

/* ------------------------------------------------------------------- media */

/* Reads metadata without adding to the project (async). Result: asset "media" JSON. */
EVO_API evo_status evo_media_probe(evo_engine* engine, const char* uri, evo_task_id* out_task);

/* Adds an asset (async). Result: {"assetId":...}. Unsupported → TASK_FAILED with EVO_ERR_UNSUPPORTED_MEDIA. */
EVO_API evo_status evo_media_import(evo_project* project, const char* uri, evo_task_id* out_task);

/* Replaces the file of a missing asset; fingerprint must match unless force != 0. */
EVO_API evo_status evo_media_relink(evo_project* project, const char* asset_id, const char* uri, int32_t force);

/* Thumbnail strip (async). Result: {"buffer":id,"width":w,"height":h,"count":n,"format":"rgba8"} */
EVO_API evo_status evo_thumbnails_request(evo_project* project, const char* asset_id, evo_ticks from, evo_ticks to,
                                          int32_t count, int32_t height_px, evo_task_id* out_task);

/* Waveform peaks (async). Result: {"buffer":id,"count":n,"format":"f32-minmax"} */
EVO_API evo_status evo_waveform_request(evo_project* project, const char* asset_id, evo_ticks from, evo_ticks to,
                                        int32_t buckets, evo_task_id* out_task);

/* Access to engine-owned buffers from task results. Pointer valid until evo_buffer_release. */
EVO_API evo_status evo_buffer_data(evo_engine* engine, evo_buffer_id buffer, const uint8_t** out_data,
                                   size_t* out_size);
EVO_API void evo_buffer_release(evo_engine* engine, evo_buffer_id buffer);

/* ------------------------------------------------------------ fonts / render (ADR-0008) */

/* Registers a TrueType/OpenType font for text layers. The bytes are copied. family is matched
 * against layer text.font.family; weight 100..900; italic 0/1. Fonts are shared by all projects. */
EVO_API evo_status evo_engine_register_font(evo_engine* engine, const char* family, int32_t weight,
                                            int32_t italic, const uint8_t* data, size_t size);

/* Renders the main composition at composition time t into a caller-owned buffer: width×height
 * RGBA8, premultiplied alpha, sRGB, rows stride bytes apart (stride >= width*4). The composition is
 * scaled to fit and centred. Renders the current state, including an open gesture.
 * Used for tests, thumbnails and platforms without a preview surface. */
EVO_API evo_status evo_render_frame(const evo_project* project, evo_ticks t, int32_t width,
                                    int32_t height, uint8_t* out_rgba, size_t stride);

/* --------------------------------------------------------- preview / playback */

/* native_surface: ANativeWindow* (Android, from Flutter SurfaceProducer) or CAMetalLayer* (iOS).
 * The engine acquires its own reference and renders on its preview thread whenever the document,
 * the shown time (evo_seek) or the quality changes; width_px×height_px is the buffer size (RGBA_8888).
 * Pass NULL to detach (app in background). Step 06 (ADR-0008): software rasterizer, Android only;
 * other platforms return EVO_ERR_UNSUPPORTED_MEDIA. */
EVO_API evo_status evo_preview_set_surface(evo_project* project, void* native_surface, int32_t width_px,
                                           int32_t height_px);

typedef enum evo_preview_quality {
  EVO_QUALITY_AUTO = 0,
  EVO_QUALITY_FULL = 1,
  EVO_QUALITY_HALF = 2,
  EVO_QUALITY_QUARTER = 3
} evo_preview_quality;

EVO_API evo_status evo_preview_set_quality(evo_project* project, evo_preview_quality quality);
EVO_API evo_status evo_preview_set_composition(evo_project* project, const char* composition_id);

/* Selection overlay (bounding box, handles) drawn by the engine on top of the frame.
 * Not implemented in step 06: the app draws the overlay (ADR-0008). */
EVO_API evo_status evo_preview_set_selection(evo_project* project, const char* layer_ids_json);

/* Hit test in preview pixels (the last evo_preview_set_surface size) → topmost layer id
 * (or empty string), using painted shapes at the shown time. */
EVO_API evo_status evo_preview_hit_test(evo_project* project, float x, float y, char** out_layer_id);

EVO_API evo_status evo_play(evo_project* project);
EVO_API evo_status evo_pause(evo_project* project);
/* Shows composition time t in the preview (step 06: the app drives playback and seeks every frame).
 * exact != 0: decode to the exact frame (scrub end); 0: nearest fast frame (while scrubbing). */
EVO_API evo_status evo_seek(evo_project* project, evo_ticks time, int32_t exact);
EVO_API evo_ticks evo_playhead(const evo_project* project);

/* ------------------------------------------------------------------ export */

/* settings_json: {"format":"mp4","video":{"codec":"h264","width","height","fps":{num,den},"bitrate"},
 *                 "audio":{"codec":"aac","bitrate"},"range":{"from","to"}}
 * Renders an immutable snapshot of the current revision (ADR-0006). Result: {"uri","bytes","duration"}. */
EVO_API evo_status evo_export_start(evo_project* project, const char* settings_json, const char* output_uri,
                                    evo_task_id* out_task);

/* Estimated output size in bytes and free space check for given settings. */
EVO_API evo_status evo_export_estimate(evo_project* project, const char* settings_json, char** out_json);

EVO_API evo_status evo_task_cancel(evo_engine* engine, evo_task_id task);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* EVOLION_ENGINE_H */
