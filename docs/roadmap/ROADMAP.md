# Evolion Editor — дорожная карта

Исходный документ: [Evolion_Editor_Development_Roadmap.pdf](Evolion_Editor_Development_Roadmap.pdf) (v1.0).
Этот файл отслеживает статус шагов.

## Принципы

- Сначала продукт и требования, затем UX/UI и архитектура, после этого код.
- Не создавать все модули заранее: структура появляется по мере подтверждения решений.
- Самые рискованные части видеодвижка проверяются прототипами до масштабной разработки.
- Проект хранится как редактируемая структура объектов и операций, а не только как итоговый MP4.
- AI Agent работает только через контролируемый Project/Timeline API.

## Шаги

| № | Шаг | Результат | Статус |
|---|---|---|---|
| 01 | Product Definition | PRD и список требований | ✅ [PRD](../product/PRD.md), [паритет с Alight Motion](../product/ALIGHT_PARITY.md) |
| 02 | UX/UI Design | карта экранов, user flows, дизайн-система, прототип | ✅ экраны, сценарии, UX-прототип, [дизайн-система](../design/DESIGN_SYSTEM.md) |
| 03 | Technical Architecture | архитектурные документы и диаграммы | ✅ [ARCHITECTURE.md](../architecture/ARCHITECTURE.md), модель проекта, C API, [эффекты](../architecture/EFFECTS.md), ADR-0002…0007 (согласовано 2026-11-29); GPU-бэкенд и 2D-растеризация дополнятся после SP-2 / SP-4 |
| 04 | Technical Spikes / PoC | технический прототип и отчёт о рисках | ⏭ следующий: [план экспериментов](../architecture/TECH_SPIKES.md) |
| 05 | Project Foundation | запускающийся каркас приложения | 🔶 C++-ядро с C API, engine_bridge, приложение (главная, редактор-оболочка, настройки, RU/EN), CI, правила Git; предпросмотр и медиа — шаг 06 |
| 06 | Core Editing Engine | базовый рабочий редактор | 🔶 вычисление кадра (C++/FFI), операции split/duplicate/reorder/update/batch, редактор: таймлайн, каркасный предпросмотр, свойства, ключевые кадры, кривые, отмена; дальше — настоящий рендер (GPU), медиа, перестановка слоёв, панели текста и фигур |
| 07 | Motion Design Engine | система Motion Design | — |
| 08 | Color, Effects & Audio | инструменты постобработки | — |
| 09 | AI Studio | редактируемые AI-проекты | — |
| 10 | Export Engine | стабильный экспорт | — |
| 11 | Backend & Cloud | серверная инфраструктура | — |
| 12 | Testing & Release | релиз MVP | — |

## Первый спринт

| Шаг | Работа | Критерий завершения | Статус |
|---|---|---|---|
| 1 | Подготовить PRD | цели, аудитория, сценарии, функции и MVP согласованы | ✅ [PRD.md](../product/PRD.md) |
| 2 | Карта экранов и user flows | определены все основные экраны и переходы | ✅ [SCREENS.md](../design/SCREENS.md), [USER_FLOWS.md](../design/USER_FLOWS.md) |
| 3 | UX-прототип главного редактора | проверены Preview, Timeline, панель инструментов, слои | ✅ прототип: [prototypes/ux_editor](../../prototypes/ux_editor/) |
| 4 | Модель проекта и Timeline | схема объектов, клипов, дорожек, времени и сериализации | ✅ [PROJECT_MODEL.md](../architecture/PROJECT_MODEL.md), [схема](../../shared/project-format/) |
| 5 | Список технических экспериментов | проверяемые PoC: декодирование, композиция, keyframes, экспорт | 📝 черновик: [TECH_SPIKES.md](../architecture/TECH_SPIKES.md) |

## Принятые решения (2026-11-29)

- [x] Платформы: общая архитектура Android + iOS с самого начала. Первым выпускается Android (разработка на Windows), iOS подключается, когда появится Mac или облачная сборка.
- [x] Первый релиз: **Motion-first, уровень Alight Motion** (решено 2026-11-29). Модель проекта строится вокруг слоёв: каждый слой — своя строка, анимируется любое свойство, есть группы, parenting, фигуры, текст, эффекты, маски, blend modes и Graph Editor. Видеомонтаж добавляется поверх.
- [x] Команда: владелец продукта + AI (Claude Code). Объём MVP режется жёстко.
- [x] AI Studio: закладывается в архитектуру сразу через API операций над проектом, реализуется после Core Editing и Motion.

Рекомендация роадмапа: общая архитектура Android+iOS с самого начала; сначала доказать Core Editing Engine
и Motion Design; AI предусмотреть через стабильный API, не задерживая выпуск первого редактора.

## Окружение разработки (Windows)

| Инструмент | Путь |
|---|---|
| Репозиторий | `D:\dev\evolion-editor` (путь без кириллицы и пробелов — требование Android Gradle Plugin) |
| Flutter SDK (stable 3.50.1) | `D:\dev\flutter` |
| JDK 17 (Temurin) | `D:\dev\jdk-17` |
| Android SDK, NDK, CMake | `D:\dev\android-sdk` |
| Pub / Gradle кэши | `D:\dev\pub-cache`, `D:\dev\gradle` |

Сборка iOS требует macOS (локально или через CI).
