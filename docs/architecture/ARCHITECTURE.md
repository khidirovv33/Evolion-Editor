# Evolion Editor — архитектура

- **Версия:** 0.1 (черновик на согласование)
- **Дата:** 2026-11-29
- **Шаг роадмапа:** 03 · Technical Architecture
- **Основано на:** [PRD](../product/PRD.md), [модель проекта](PROJECT_MODEL.md), ADR [0001](adr/0001-initial-stack.md)–[0007](adr/0007-color-pipeline.md),
  результаты экспериментов [SP-0](../../prototypes/spikes/sp0_ffi_texture/REPORT.md), [SP-3](../../prototypes/spikes/sp3_animation/REPORT.md),
  [SP-7](../../prototypes/spikes/sp7_project_model/REPORT.md), [SP-9](../../prototypes/spikes/sp9_ffmpeg/REPORT.md)

Решения, которые зависят от замеров на телефоне, помечены **⏳ SP-n**: они фиксируются после соответствующего эксперимента.

---

## 1. Общая схема

```mermaid
flowchart TB
    subgraph Flutter["Flutter / Dart — интерфейс"]
        UI[Экраны и панели<br/>evolion_ui]
        VM[Состояние экранов<br/>только для чтения]
        Bridge[engine_bridge<br/>dart:ffi + события]
    end
    subgraph Core["C++ ядро — libevolion_engine"]
        API[C API<br/>evolion_engine.h]
        PM[Project Manager<br/>модель, операции, undo, журнал]
        TL[Timeline / Animation<br/>вычисление сцены]
        RG[Render Graph<br/>композиция, эффекты, цвет]
        AU[Audio Engine<br/>микшер, часы]
        EX[Export]
        MB[MediaBackend<br/>интерфейс]
        GPU[GPU Backend<br/>интерфейс]
    end
    subgraph Platform["Платформа"]
        AND[Android: Kotlin + NDK Media<br/>MediaCodec, Vulkan/GLES ⏳SP-2, Oboe]
        IOS[iOS: Swift<br/>AVFoundation, VideoToolbox, Metal]
    end
    AI[AI Studio<br/>операции → тот же API]
    Cloud[Backend, необязателен<br/>Go + PostgreSQL]

    UI --> VM --> Bridge --> API
    API --> PM --> TL --> RG
    PM --> AU
    RG --> GPU
    TL --> AU
    EX --> RG
    EX --> AU
    RG --> MB
    AU --> MB
    MB --> AND
    MB --> IOS
    GPU --> AND
    GPU --> IOS
    AI --> API
    AI -.-> Cloud
```

**Главное правило:** интерфейс ничего не вычисляет и не хранит как источник истины. Проектом владеет C++-ядро
([ADR-0005](adr/0005-engine-owns-project-model.md)); Flutter отправляет операции и показывает состояние.

## 2. Модули

| Модуль | Язык | Где в репозитории | Ответственность | Не делает |
|---|---|---|---|---|
| **App** | Dart | `apps/mobile/lib` | навигация, экраны, панели, жесты, локализация | не меняет проект напрямую, не рисует кадры |
| **evolion_ui** | Dart | `apps/mobile/packages/evolion_ui` | токены, тема, компоненты ([DESIGN_SYSTEM](../design/DESIGN_SYSTEM.md)) | не знает о проекте |
| **engine_bridge** | Dart | `apps/mobile/packages/engine_bridge` | привязки FFI (генерируются `ffigen` из `evolion_engine.h`), поток событий, типизированные обёртки | не содержит логики |
| **Project Manager** | C++ | `engine/project` | модель, операции с обратными, транзакции, undo/redo, журнал, снимки, миграции ([SP-7](../../prototypes/spikes/sp7_project_model/REPORT.md)) | не рисует |
| **Timeline / Animation** | C++ | `engine/timeline`, `engine/animation` | время в тиках, иерархия групп, keyframes, parenting, вычисление сцены на момент T ([SP-3](../../prototypes/spikes/sp3_animation/REPORT.md)) | не знает о GPU |
| **Render Graph** | C++ | `engine/renderer` | граф кадра: источники → маски → эффекты → наложение; кэш кадров; одинаков для preview и export | не знает о платформе |
| **Effects** | C++ + шейдеры | `engine/effects`, `shared/effects` | каталог эффектов, параметры, шейдеры ([EFFECTS](EFFECTS.md)) | |
| **Color** | C++ + шейдеры | `engine/color` | преобразования цвета, режим смешивания проекта (по умолчанию как в Alight Motion), LUT, scopes ([ADR-0007](adr/0007-color-pipeline.md)) | |
| **Audio Engine** | C++ | `engine/audio` | микшер, громкость, панорама, fade, ресемплинг, аудиочасы | |
| **Export** | C++ | `engine/export` | рендер вне реального времени, кодирование, упаковка, очередь, отмена | |
| **MediaBackend** | C++ интерфейс | `engine/media` | demux / decode / encode / mux / метаданные / миниатюры ([ADR-0004](adr/0004-role-of-ffmpeg.md)) | |
| **GPU Backend** | C++ интерфейс | `engine/gpu` | текстуры, буферы, шейдеры, проходы рендера | |
| **Android platform** | Kotlin + C++ | `apps/mobile/android`, `engine/platform/android` | поверхность Flutter, медиатека, разрешения, NDK Media, Vulkan/GLES ⏳SP-2, Oboe, фоновой экспорт | |
| **iOS platform** | Swift + C++ | `apps/mobile/ios`, `engine/platform/apple` | поверхность Flutter, PhotoKit, AVFoundation, VideoToolbox, Metal | |
| **AI Studio** | Dart + сервер | `apps/mobile/lib/features/ai_studio`, `backend/internal/ai` | запрос → план → транзакция операций через тот же C API (PRD AI-0) | не обходит валидацию |
| **Backend** | Go | `backend/` | аккаунты, синхронизация, AI-прокси — только когда нужны (шаг 11) | не нужен для монтажа |
| **project-format** | JSON Schema + JS | `shared/project-format` | схема, эталонный валидатор и вычислитель, тестовые векторы | |

Зависимости идут **только вниз** по таблице: ядро не знает о Flutter, Render Graph не знает о платформе (только
об интерфейсах `MediaBackend` и `GpuBackend`).

## 3. Граница Dart ↔ C++

API ядра — **C ABI** ([`shared/engine-api/evolion_engine.h`](../../shared/engine-api/evolion_engine.h)): один
заголовок для Dart (`ffigen`), Kotlin (JNI) и Swift.

| Что | Как передаётся | Почему |
|---|---|---|
| Операции и транзакции | JSON-строка (формат PROJECT_MODEL §9) → результат JSON (обратная транзакция или ошибка) | тот же формат, что в журнале и у AI; операции маленькие и редкие (≤ 60 в секунду при перетаскивании); применение 0,02 мс ([SP-7](../../prototypes/spikes/sp7_project_model/REPORT.md)) |
| Чтение состояния | JSON-фрагмент по id объекта или для всего проекта; номер ревизии | интерфейс перечитывает только изменившееся |
| События | `Dart_PostCObject` в `ReceivePort` ([SP-0](../../prototypes/spikes/sp0_ffi_texture/REPORT.md)): изменение проекта (ревизия + id), позиция воспроизведения, прогресс экспорта, ошибки | без опроса, без блокировки UI |
| Кадры предпросмотра | GPU-текстура через Flutter `SurfaceProducer` | без копирования через CPU ([SP-0](../../prototypes/spikes/sp0_ffi_texture/REPORT.md)) |
| Миниатюры, waveform | запрос → готовые пиксели/сэмплы в буфере ядра, Dart получает указатель и размер | большие данные без сериализации |
| Позиция playhead при воспроизведении | событие с номером кадра раз в кадр | дешёвое сообщение |

**Синхронность.** Вызовы, которые меняют проект, синхронные и быстрые (ядро применяет операцию в потоке модели и
сразу возвращает результат). Всё долгое (импорт, миниатюры, экспорт) — асинхронно, результат приходит событием.

## 4. Потоки

Подробно — [ADR-0006](adr/0006-threading-model.md).

| Поток | Владелец | Что делает |
|---|---|---|
| UI (Dart) | Flutter | интерфейс, жесты, вызовы API |
| Модель | ядро | применяет операции, undo/redo, журнал, публикует **неизменяемые снимки** проекта для остальных потоков |
| Рендер | ядро | по vsync берёт последний снимок, вычисляет сцену, строит и выполняет граф кадра на GPU |
| Декодеры | ядро / платформа | по одному на активный видеоисточник: опережающее декодирование кадров в очередь |
| Аудио | платформа (Oboe / AVAudioEngine) | колбэк реального времени: микшер без блокировок и аллокаций; задаёт часы воспроизведения |
| Фоновые задачи | ядро | импорт, миниатюры, waveform, снимки проекта, экспорт |

Обмен между потоками — через очереди сообщений и снимки по ревизии; общих изменяемых данных нет.

## 5. Ключевые сценарии

### 5.1 Пользователь тянет слой на холсте

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant C as Ядро: модель
    participant R as Ядро: рендер
    participant F as Flutter Texture
    UI->>C: begin_tx("трансформация")
    loop каждый кадр жеста
        UI->>C: apply_op(prop.set / key.set)
        C-->>C: валидация, применение, ревизия+1
        C-->>R: новый снимок
        R->>F: кадр на ближайший vsync
    end
    UI->>C: commit_tx()
    C-->>C: журнал + fsync (0,9 мс, SP-7)
    C-->>UI: событие: проект изменён (ревизия, id слоя)
```

Undo откатывает всю транзакцию жеста одним шагом.

### 5.2 Воспроизведение

Аудиочасы — главные. Рендер на каждый vsync спрашивает время у аудиочасов, вычисляет сцену на это время и берёт из
очередей декодеров кадры с ближайшими метками. Не успели — кадр пропускается, время не сдвигается (PRD PRV-4).

### 5.3 Экспорт

Экспорт берёт **неизменяемую копию** проекта (снимок ревизии), рендерит тот же граф кадра кадр за кадром, не в
реальном времени, и передаёт кадры в аппаратный кодер через `MediaBackend`; звук — тем же микшером. Редактирование
во время экспорта не влияет на результат.

### 5.4 AI Studio

Запрос пользователя → сервер AI (провайдер заменяемый) → план → **транзакция операций в формате PROJECT_MODEL §9** →
`evo_apply_tx` → обычная валидация и журнал. Пользователь видит результат на таймлайне и откатывает его одним undo.

## 6. Хранение

По [PROJECT_MODEL §8](PROJECT_MODEL.md#8-хранение) и [SP-7](../../prototypes/spikes/sp7_project_model/REPORT.md):
пакет проекта на устройстве, журнал транзакций с fsync, атомарные снимки, резервные копии, миграции. Медиа не
копируются по умолчанию — ссылка на системную медиатеку + отпечаток для поиска при перемещении.

## 7. Ошибки и диагностика

| Слой | Подход |
|---|---|
| C API | каждая функция возвращает код (`evo_status`); текст последней ошибки — `evo_last_error()`; ядро не бросает исключения через границу |
| Операции | неверная операция отклоняется целиком, проект не меняется (SP-7) |
| Медиа | неподдерживаемый файл → понятное сообщение с названием формата (PRD MED-4) |
| Логи | один формат для Dart/C++/Kotlin/Swift; без медиа, путей пользователя и секретов (PRD §9) |
| Сбои | crash reporting на шаге 12; восстановление проекта — журнал |

## 8. Сборка

| Часть | Как собирается |
|---|---|
| C++ ядро | CMake; Android — через Gradle `externalNativeBuild` (NDK 28), iOS — CMake → XCFramework; хост (Windows/Linux/macOS) — для тестов и бенчмарков |
| Flutter | `apps/mobile`, пакеты `evolion_ui`, `engine_bridge` через path-зависимости |
| Привязки | `ffigen` из `shared/engine-api/evolion_engine.h` |
| Формат проекта | `shared/project-format`: `npm test` |
| CI (шаг 05) | GitHub Actions: Dart-тесты, `npm test`, C++-тесты на хосте, сборка Android APK; macOS-раннер для iOS позже |

## 9. Решения, ожидающие экспериментов

| Вопрос | Варианты | Решится в |
|---|---|---|
| GPU-бэкенд Android | Vulkan (основной) + GLES (запасной) / только GLES | ⏳ SP-2 |
| Текст и векторы | Skia / ThorVG + HarfBuzz + FreeType | ⏳ SP-4 |
| Пул декодеров, прокси для 4K | по пределам `MediaCodec` на устройствах | ⏳ SP-1 |
| Буферизация кадров, лимиты памяти | по классу устройства | ⏳ SP-8 |
| Групповой fsync журнала | если fsync на флэш > 2 мс | ⏳ SP-7 на телефоне |
| Вычисление анимации в нескольких потоках | если 10 000 свойств > 1 мс на телефоне | ⏳ SP-3 на телефоне |
