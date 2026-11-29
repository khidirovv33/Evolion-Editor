# Evolion Editor

**EVOLUTION OF MOTION**

Профессиональный мобильный видеоредактор для iOS и Android с AI-ассистентом:
многослойный монтаж, анимация по keyframes, цветокоррекция, эффекты, аудио и экспорт.
AI собирает **редактируемый** проект через валидируемый внутренний API, а не готовый MP4.

![UI concept](docs/design/ui-concept.webp)

## Документация

| Документ | Описание |
|---|---|
| [docs/roadmap/ROADMAP.md](docs/roadmap/ROADMAP.md) | Дорожная карта: 12 шагов, первый спринт, статус |
| [docs/product/PRD.md](docs/product/PRD.md) | PRD: продукт, аудитория, сценарии, требования и объём MVP |
| [docs/product/ALIGHT_PARITY.md](docs/product/ALIGHT_PARITY.md) | Паритет с Alight Motion: функции, требования, релизы |
| [prototypes/ux_editor](prototypes/ux_editor/) | UX-прототип главного редактора (Flutter) |
| [docs/product/TZ.md](docs/product/TZ.md) | Техническое задание v1.0 (рабочее название — Vexa Studio) |
| [docs/design/BRAND.md](docs/design/BRAND.md) | Бренд, палитра и UI-принципы |
| [docs/design/DESIGN_SYSTEM.md](docs/design/DESIGN_SYSTEM.md) | Дизайн-система: токены, компоненты, доступность |
| [apps/mobile/packages/evolion_ui](apps/mobile/packages/evolion_ui/) | Flutter-пакет дизайн-системы и галерея компонентов |
| [docs/design/SCREENS.md](docs/design/SCREENS.md) | Карта экранов, панели, состояния, жесты |
| [docs/design/USER_FLOWS.md](docs/design/USER_FLOWS.md) | Пользовательские сценарии S1–S6 |
| [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md) | Архитектура: модули, граница Dart ↔ C++, потоки, сценарии |
| [docs/architecture/EFFECTS.md](docs/architecture/EFFECTS.md) | Эффекты: формат описания и каталог 1.0 |
| [shared/engine-api](shared/engine-api/) | C API ядра (черновик) |
| [docs/architecture/PROJECT_MODEL.md](docs/architecture/PROJECT_MODEL.md) | Модель проекта и Timeline: сущности, время, вычисление кадра, хранение, операции |
| [shared/project-format/](shared/project-format/) | JSON Schema формата проекта, валидатор, пример |
| [docs/architecture/TECH_SPIKES.md](docs/architecture/TECH_SPIKES.md) | План технических экспериментов (PoC) с критериями |
| [docs/architecture/adr/](docs/architecture/adr/) | Архитектурные решения (ADR) |

## Архитектура (предварительно)

| Слой | Технология |
|---|---|
| Mobile UI | Flutter / Dart |
| Android интеграция | Kotlin |
| iOS интеграция | Swift (AVFoundation, VideoToolbox, Metal) |
| Native core: timeline, композиция, эффекты | C++ |
| Кодеки и контейнеры | системные API: MediaCodec / AVFoundation ([ADR-0004](docs/architecture/adr/0004-role-of-ffmpeg.md)) |
| GPU | Metal (iOS), Vulkan / Android graphics (Android) |
| Backend (необязателен для локального монтажа) | Go + PostgreSQL + S3 |
| CI | GitHub Actions |

Стек подтверждается техническими прототипами, см. [ADR-0001](docs/architecture/adr/0001-initial-stack.md).

## Шаги разработки

01 Product Definition → 02 UX/UI Design → 03 Technical Architecture → 04 Technical Spikes / PoC →
05 Project Foundation → 06 Core Editing Engine → 07 Motion Design Engine → 08 Color, Effects & Audio →
09 AI Studio → 10 Export Engine → 11 Backend & Cloud → 12 Testing & Release.

Подробности и статус: [docs/roadmap/ROADMAP.md](docs/roadmap/ROADMAP.md).

## Структура

| Путь | Что это |
|---|---|
| [apps/mobile](apps/mobile/) | Flutter-приложение, пакеты [evolion_ui](apps/mobile/packages/evolion_ui/) и [engine_bridge](apps/mobile/packages/engine_bridge/) |
| [engine](engine/) | C++-ядро и его C API |
| [shared](shared/) | формат проекта, C API, каталог эффектов |
| [docs](docs/) | продукт, дизайн, архитектура, роадмап |
| [prototypes](prototypes/) | UX-прототип и технические эксперименты (одноразовый код) |

Как работать с репозиторием — [CONTRIBUTING.md](CONTRIBUTING.md).

## Ветки

- `main` — защищённая стабильная ветка.
- `develop` — интеграционная ветка.
- `feature/*` — задачи, слияние через pull request.
