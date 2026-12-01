# Команда разработки Evolion

Как главный Claude и агенты работают параллельно, не мешая друг другу (предложение владельца продукта, 2026-12-01).

## Роли и владение файлами

Агент меняет **только свои файлы**. Нужна правка в чужой зоне → пишет об этом в отчёте, правку делает владелец
или главный Claude при интеграции.

| Роль | Зона ответственности | Владеет |
|---|---|---|
| **Главный Claude** | архитектура, контракты, план, интеграция, финальная проверка | `docs/**`, `shared/**`, `engine/CMakeLists.txt`, `apps/mobile/packages/engine_bridge/lib/src/api.dart`, `.github/**`, слияние веток |
| **Агент 1 · Flutter UI** | экраны и виджеты приложения | `apps/mobile/lib/features/**`, `apps/mobile/lib/l10n/*.arb`, `apps/mobile/test/**`, `apps/mobile/packages/evolion_ui/**` (новые компоненты) |
| **Агент 2 · Engine и FFI** | C API, вычисление кадра, привязки | `engine/api/**`, `engine/animation/**`, `engine/core/**`, `engine/tests/test_api.cpp`, `engine/tests/test_animation.cpp`, `shared/engine-api/evolion_engine.h` (только реализация уже объявленного), `engine_bridge/lib/src/ffi_engine.dart`, `engine_bridge/test/evaluate_test.dart` |
| **Агент 3 · Timeline и операции** | операции над проектом в C++ и `FakeEngine` | `engine/project/**`, `engine/tests/test_project.cpp`, `engine/tests/gen.h`, `engine_bridge/lib/src/fake_engine.dart` (класс `_Ops`), `engine_bridge/test/contract.dart` |
| **Агент 4 · Ревью и тесты** | независимая проверка после интеграции | только отчёт; исправления делают владельцы |

## Правила

1. **Сначала контракт, потом код.** Форматы операций, C API и Dart-интерфейс фиксирует главный Claude
   ([PROJECT_MODEL §9.1–9.2](architecture/PROJECT_MODEL.md#91-точный-формат-операций-контракт-ядра-версия-шага-06),
   `evolion_engine.h`, `engine_bridge/lib/src/api.dart`). Агенты контракт не меняют.
2. **Отдельная копия репозитория** (git worktree) и отдельная ветка на каждого агента.
3. **Каждый агент сдаёт работу с тестами**, которые проходят у него; анализатор и сборка — без замечаний.
4. **Интеграция — главный Claude:** слияние веток в `develop`, полный прогон всех проверок
   ([CONTRIBUTING](../CONTRIBUTING.md#проверки)), сборка Android APK.
5. **Независимое ревью** агентом 4 после интеграции; найденное исправляется до пуша.
6. **В `main` — только через pull request с зелёным CI**; финальная проверка — на реальном устройстве.

## Ограничения

Гарантии отсутствия ошибок нет: контроль даёт тесты, ревью и CI. Параллельная работа расходует заметно больше
ресурсов, поэтому команда собирается под конкретную задачу, а не держится постоянно.

## Состав под задачу «Рендер предпросмотра» (шаг 06, ADR-0008)

Контракт: [ADR-0008](architecture/adr/0008-preview-rendering.md), `engine/renderer/include/evo/render.h`,
`evolion_engine.h` (fonts / render / preview), `engine_bridge/lib/src/api.dart` (`renderFrame`, `createPreview`,
`PreviewSurface`, `registerFont`), `engine/api/src/internal.h`, `engine/api/src/render_api.cpp` — главный Claude.

| Агент | Владеет |
|---|---|
| **R · Ядро рендера** | `engine/renderer/src/**`, `engine/third_party/stb/**`, `engine/tests/test_render.cpp`, `engine/tests/golden/**` |
| **P · Предпросмотр Android и FFI** | `engine/api/src/preview_api.cpp`, `engine/platform/android/**`, `apps/mobile/android/**`, `engine_bridge/lib/src/ffi_engine.dart`, `engine_bridge/lib/src/preview_channel.dart` (новый), `engine_bridge/test/render_test.dart` (новый) |
| **U · Экран редактора** | `apps/mobile/lib/features/editor/**`, `apps/mobile/lib/app/bootstrap.dart`, `apps/mobile/lib/l10n/*.arb`, `apps/mobile/test/**` |
