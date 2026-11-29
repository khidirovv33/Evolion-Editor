# Evolion Editor — мобильное приложение (Flutter)

| Путь | Что это |
|---|---|
| `lib/app` | запуск, выбор ядра (C++ или демо), логирование, локализация, настройки |
| `lib/features/home` | главная: проекты, «Новый проект», AI Studio «Скоро» |
| `lib/features/editor` | оболочка редактора (шаг 05): транзакции, слои, отмена/повтор; предпросмотр — шаг 06 |
| `lib/features/settings` | язык, о приложении, лицензии |
| `lib/l10n` | строки RU (основной) и EN |
| `packages/evolion_ui` | дизайн-система |
| `packages/engine_bridge` | мост к C++-ядру (FFI) и демо-ядро |

Android собирает C++-ядро из `../../engine` через Gradle (`externalNativeBuild`) и кладёт `libevolion_engine.so` в APK.
Если ядро не загрузилось (например, запуск на компьютере), приложение работает в демо-режиме на `FakeEngine`.

```bash
flutter test
```

```bash
flutter build apk --release
```
