# C API ядра Evolion (черновик v1)

[`evolion_engine.h`](evolion_engine.h) — единая граница между ядром на C++ и Flutter (`ffigen`), Kotlin (JNI) и Swift.
Решение и правила — [ADR-0005](../../docs/architecture/adr/0005-engine-owns-project-model.md), обзор —
[ARCHITECTURE.md §3](../../docs/architecture/ARCHITECTURE.md#3-граница-dart--c).

Статус: заголовок компилируется как C11, C++20 и под Android arm64; реализации пока нет — она появится на шаге 05–06
из кода экспериментов SP-0, SP-3, SP-7.

| Группа | Функции |
|---|---|
| Ядро | `evo_engine_create/destroy`, `evo_last_error`, `evo_free`, события (`evo_set_event_callback`, `evo_set_dart_port`) |
| Проекты | `evo_project_create/open/close/save`, `evo_project_get_json`, `evo_project_revision`, `evo_list_projects` |
| Изменения | `evo_apply_tx`, жесты `evo_gesture_begin/apply/end`, `evo_undo/redo` |
| Медиа | `evo_media_probe/import/relink`, `evo_thumbnails_request`, `evo_waveform_request`, буферы |
| Предпросмотр | `evo_preview_set_surface/quality/composition/selection`, `evo_preview_hit_test`, `evo_play/pause/seek` |
| Экспорт | `evo_export_start/estimate`, `evo_task_cancel` |
