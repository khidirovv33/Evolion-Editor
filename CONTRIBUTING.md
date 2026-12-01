# Правила разработки Evolion Editor

Основано на [роадмапе §6](docs/roadmap/ROADMAP.md) и [архитектуре](docs/architecture/ARCHITECTURE.md).

## Ветки

| Ветка | Назначение | Как попадают изменения |
|---|---|---|
| `main` | стабильная версия; из неё — релизы | только pull request из `develop` (или `hotfix/*`) с зелёным CI |
| `develop` | интеграция текущей работы | pull request из рабочих веток с зелёным CI |
| `feature/<коротко>` | одна задача: `feature/timeline-trim` | от `develop` |
| `fix/<коротко>` | исправление | от `develop` |
| `hotfix/<коротко>` | срочное исправление релиза | от `main`, потом слить и в `develop` |

Ветки маленькие: одна задача с критериями приёмки → одна ветка → один pull request.

## Коммиты

- Заголовок по-английски, в повелительном наклонении, до ~70 символов: `Add trim handles to the timeline`.
- Тело — что и зачем, если не очевидно из заголовка.
- Генерируемые файлы (`lib/l10n/app_localizations*.dart`, `shared/project-format/vectors`) коммитятся вместе с источником.

## Pull request

Перед открытием:

1. Все проверки проходят локально (раздел «Проверки»).
2. Новая логика покрыта тестами: таймлайн, время, формат проекта и операции — обязательно (роадмап §6).
3. Изменение формата проекта → обновлены схема, валидатор, эталон, векторы и `PROJECT_MODEL.md`; нужна ли миграция.
4. Новое архитектурное решение → ADR в `docs/architecture/adr/`.
5. Интерфейс — только токены и компоненты `evolion_ui`, строки — в `lib/l10n/*.arb` (RU и EN).

Слияние — после зелёного CI и просмотра. Непроверенный код в `main` не попадает.

## Проверки

```bash
cd shared/project-format && npm test
```

```bash
cmake -S engine -B engine/build -G Ninja && cmake --build engine/build && ctest --test-dir engine/build
```

```bash
cd apps/mobile && flutter analyze && flutter test
```

```bash
cd apps/mobile/packages/evolion_ui && flutter test
```

```bash
cd apps/mobile/packages/engine_bridge && flutter test
```

CI (`.github/workflows/ci.yml`) запускает всё это на каждый push и pull request в `main` / `develop` и собирает APK.

## Окружение (Windows)

Путь к репозиторию — без кириллицы и пробелов (`D:\dev\evolion-editor`): Android Gradle Plugin иначе не собирает.
Инструменты — в `D:\dev` (Flutter, JDK 17, Android SDK/NDK, llvm-mingw); список — в [ROADMAP](docs/roadmap/ROADMAP.md#окружение-разработки-windows).
