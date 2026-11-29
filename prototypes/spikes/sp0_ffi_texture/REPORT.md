# SP-0 · Flutter ↔ C++ (FFI) и кадры из C++ во Flutter Texture

- **План:** [TECH_SPIKES.md § SP-0](../../../docs/architecture/TECH_SPIKES.md#sp-0-каркас-flutter--c-и-вывод-кадров)
- **Статус:** 🔶 собрано; **не запускалось** — нет телефона, эмулятор на этой машине не стартует (см. ниже)
- **Дата:** 2026-11-29

## Что построено

```mermaid
flowchart LR
    subgraph Dart
      UI[Экран SP-0] -- dart:ffi --> FFI[sp0_start / stop / set_layers / noop]
      Port[ReceivePort] 
    end
    subgraph Kotlin
      MA[MainActivity] -- createSurfaceProducer --> SP[SurfaceProducer]
    end
    subgraph C++ libevolion_sp0.so
      RT[Поток рендера: ALooper + AChoreographer] --> GL[EGL + GLES 3: N слоёв]
    end
    UI -- MethodChannel createTexture --> MA
    SP -- Surface через JNI --> RT
    GL -- BufferQueue, без копирования CPU --> TX[Flutter Texture]
    RT -- Dart_PostCObject: статистика раз в секунду --> Port
```

| Часть | Решение |
|---|---|
| Вывод кадров | `TextureRegistry.createSurfaceProducer()` (актуальный API Flutter 3.50, работает и с Impeller). C++ получает `Surface` один раз через JNI и рисует в него через EGL. Буфер уходит в композитор Flutter как внешняя текстура — копирования пикселей через CPU нет по построению |
| Потеря поверхности | колбэки `onSurfaceAvailable` / `onSurfaceCleanup`: Flutter может пересоздать поверхность (фон, смена рендерера) — C++ переподключается |
| Темп кадров | свой поток с `ALooper`, кадры по `AChoreographer` (vsync). `postFrameCallback64` (API 29+) ищется через `dlsym`, на API 26–28 — старый вариант. `eglSwapInterval(0)`: темп задаёт vsync, а не блокировка swap |
| Управление | Dart → C++ напрямую через `dart:ffi` (без MethodChannel): старт, стоп, число слоёв, замер вызова |
| Обратная связь | C++ → Dart через `Dart_PostCObject` (Dart API DL) в `ReceivePort`: fps, время кадра (среднее и p95), пропуски vsync, размер поверхности |
| Сцена | N скруглённых прямоугольников с градиентом и сглаживанием (SDF во фрагментном шейдере) — нагрузка, похожая на слои-фигуры; ползунок 0…400 слоёв |
| Сборка | CMake 3.22.1 + NDK 28.2 через `externalNativeBuild`, C++20, `-Wall -Wextra` без предупреждений, `minSdk 26` |

## Результаты

| Критерий (TECH_SPIKES) | Порог | Результат |
|---|---|---|
| Сборка Flutter + C++ под Android | — | ✅ release APK 42 МБ, `libevolion_sp0.so` ≈ 440 КБ (arm64) |
| Кадры C++ видны во Flutter Texture | — | ⏳ нужен телефон (эмулятор не запустился) |
| 1080×1920 стабильно 60 fps | эталонное устройство | ⏳ нужен телефон |
| Задержка «кадр готов → экран» | ≤ 2 кадра | ⏳ нужен телефон + Perfetto |
| Нет копирования через CPU | профилировщик | ✅ по построению (BufferQueue → внешняя текстура); ⏳ подтвердить Perfetto на телефоне |
| Вызов FFI | ≤ 10 мкс | ⏳ кнопка «Замер FFI» на телефоне |

## Как повторить замеры на телефоне

1. Включить «Отладку по USB», подключить телефон.
2. `flutter run --release` в этой папке.
3. На экране: ползунок слоёв 40 → 400, смотреть «C++ fps», «кадр CPU p95», «пропуски vsync»; нажать «Замер FFI».
4. Для задержки и копирования: записать трассу Perfetto (`adb shell perfetto … -t 10s gfx view`) и посмотреть путь буфера
   `evolion_sp0` → SurfaceFlinger.

## Эмулятор (2026-11-29)

Установлен Android Emulator 37.3.10 + образ `android-35 google_apis x86_64` (в `D:\dev\android-sdk`, AVD `evo_api35`
в `D:\dev\.android\avd`). WHPX определяется как рабочий, видеокарта (RTX 3060 / SwiftShader) инициализируется,
но процесс QEMU завершается с кодом 1 через несколько секунд после «WHPX accelerator is operational» — без ошибки
в логе и без дампа, и с `-gpu host`, и с `-gpu swiftshader_indirect`. Вероятная причина — совместимость этой версии
эмулятора с WHPX на Windows 10 (19045); не проверено. Для SP-0 эмулятор не обязателен: пороги измеряются только
на телефоне.

## Наблюдения и решения

1. **Граница Dart ↔ C++:** управление — `dart:ffi` (дёшево, синхронно); события из C++ — `Dart_PostCObject`;
   MethodChannel только для разовой передачи `Surface`, которую нельзя получить без Java/Kotlin.
2. В продукте привязки генерируются `ffigen` из C-заголовка ядра (для SP-0 написаны вручную, 5 функций).
3. Flutter добавляет в APK `armeabi-v7a`, несмотря на `abiFilters`; для продукта ограничить ABI флагом
   `--target-platform android-arm64,android-x64`.
