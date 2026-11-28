# Evolion Editor

**EVOLUTION OF MOTION**

Профессиональный мобильный видеоредактор для iOS и Android с AI-ассистентом:
многослойный монтаж, анимация по keyframes, цветокоррекция, эффекты, аудио и экспорт.
AI собирает **редактируемый** проект через валидируемый внутренний API, а не готовый MP4.

![UI concept](docs/design/ui-concept.webp)

## Документация

| Документ | Описание |
|---|---|
| [docs/TZ.md](docs/TZ.md) | Техническое задание v1.0 (рабочее название — Vexa Studio) |
| [docs/BRAND.md](docs/BRAND.md) | Бренд, палитра и UI-принципы |
| [docs/adr/](docs/adr/) | Архитектурные решения (ADR) |

## Архитектура (предварительно)

| Слой | Технология |
|---|---|
| Mobile UI | Flutter / Dart |
| Android интеграция | Kotlin |
| iOS интеграция | Swift (AVFoundation, VideoToolbox, Metal) |
| Native core: timeline, композиция, эффекты | C++ |
| Кодеки и контейнеры | FFmpeg + системные API |
| GPU | Metal (iOS), Vulkan / Android graphics (Android) |
| Backend (необязателен для локального монтажа) | Go + PostgreSQL + S3 |
| CI | GitHub Actions |

Стек подтверждается техническими прототипами (этап 0), см. [ADR-0001](docs/adr/0001-initial-stack.md).

## Этапы

0. Исследование и прототипы: Flutter ↔ C++ FFI, воспроизведение, аппаратное декодирование, GPU, тестовый экспорт, лицензии.
1. MVP редактора: проект, импорт, preview, timeline, trim/split, текст, музыка, экспорт, автосохранение.
2. Timeline и Motion: многослойность, keyframes, кривые, маски, blend modes, переходы.
3. Color и Effects: цветокоррекция, Lift/Gamma/Gain, кривые, LUT, scopes, каталог эффектов.
4. AI Studio: анализ исходников, монтажный план, применение операций через внутренний API.
5. Стабилизация и релиз.

## Ветки

- `main` — защищённая стабильная ветка.
- `develop` — интеграционная ветка.
- `feature/*` — задачи, слияние через pull request.
