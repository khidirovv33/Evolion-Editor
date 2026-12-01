# Evolion engine (C++)

Ядро редактора: модель проекта, операции, undo/redo, журнал, время, анимация и C API
([ARCHITECTURE.md](../docs/architecture/ARCHITECTURE.md), [ADR-0005](../docs/architecture/adr/0005-engine-owns-project-model.md)).

| Модуль | Что внутри | Происхождение |
|---|---|---|
| `core` | время в тиках, кадры, таймкод (ADR-0002) | — |
| `animation` | keyframes, easing, вычисление сцены, загрузка из JSON | спайк SP-3 |
| `project` | операции с обратными, транзакции, журнал, снимки, восстановление, undo/redo, жесты | спайк SP-7 |
| `api` | реализация [`evolion_engine.h`](../shared/engine-api/evolion_engine.h) | — |

Статус шага 05: работают ядро, проекты, транзакции, жесты, undo/redo, события. Медиа, предпросмотр и экспорт
возвращают «не реализовано (шаг 06)».

## Сборка и тесты на компьютере

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build build
```

```bash
./build/evo_tests
```

Тесты используют общие векторы `shared/project-format/vectors` (эталон на JS).

## Android

Библиотека `libevolion_engine.so` (только 42 функции `evo_*` в экспорте, ≈ 0,8 МБ после strip):

```bash
cmake -S . -B build-android -G Ninja -DCMAKE_TOOLCHAIN_FILE=$ANDROID_NDK/build/cmake/android.toolchain.cmake -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-26 -DANDROID_STL=c++_static
```

В приложении собирается через Gradle `externalNativeBuild` (шаг 06).

## Сторонний код

`third_party/nlohmann/json.hpp` — nlohmann/json 3.12.0 (MIT); `third_party/dart` — Dart API DL (BSD-3-Clause).
