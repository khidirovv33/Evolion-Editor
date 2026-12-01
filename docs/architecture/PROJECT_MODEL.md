# Evolion Editor — модель проекта и Timeline

- **Версия:** 1.0 (согласовано 2026-11-29)
- **Дата:** 2026-11-29
- **Шаг:** первый спринт, шаг 4 · основа для шага 03 роадмапа (Technical Architecture)
- **Связано:** [PRD](../product/PRD.md), [паритет с Alight Motion](../product/ALIGHT_PARITY.md),
  [ADR-0002 время](adr/0002-time-representation.md), [ADR-0003 время слоя](adr/0003-layer-timing-model.md)
- **Формальная схема:** [shared/project-format/schema/project.schema.json](../../shared/project-format/schema/project.schema.json)
- **Пример:** [shared/project-format/examples/trailer.evproj/project.json](../../shared/project-format/examples/trailer.evproj/project.json)

Документ описывает **что хранится** и **как вычисляется**. Это единый контракт для Flutter-интерфейса,
C++-движка, журнала операций и AI Studio: все они читают и меняют проект только в этих терминах.

---

## 1. Принципы

1. **Проект — описание, а не результат.** Хранятся объекты, параметры и анимация; кадры получает рендерер (PRD AI-0, FX-10).
2. **Точное время.** Целые тики, 1 тик = 1/705 600 000 с ([ADR-0002](adr/0002-time-representation.md)).
3. **Стабильные идентификаторы.** У каждого объекта (проект, ассет, композиция, слой, эффект, маска, keyframe, маркер)
   постоянный `id` — ULID-строка. Ссылки только по `id`, никогда по индексу.
4. **Любое свойство анимируемо** единым механизмом (раздел 5).
5. **Меняется только через операции** (раздел 9): интерфейс, undo/redo, журнал восстановления и AI используют один API.
6. **Версионирование:** у формата есть `schemaVersion`, старые проекты мигрируют вперёд (раздел 8.4).

## 2. Обзор сущностей

```mermaid
classDiagram
    Project "1" *-- "1..*" Composition
    Project "1" *-- "*" Asset
    Project "1" *-- "1" ProjectSettings
    Composition "1" *-- "*" Layer
    Composition "1" *-- "*" Marker
    Layer <|-- VideoLayer
    Layer <|-- ImageLayer
    Layer <|-- AudioLayer
    Layer <|-- TextLayer
    Layer <|-- ShapeLayer
    Layer <|-- GroupLayer
    Layer <|-- AdjustmentLayer
    Layer <|-- SolidLayer
    GroupLayer "1" *-- "*" Layer
    Layer "1" *-- "1" Transform
    Layer "1" *-- "*" Effect
    Layer "1" *-- "*" Mask
    Layer ..> Layer : parentId
    VideoLayer ..> Asset : source.assetId
    ImageLayer ..> Asset
    AudioLayer ..> Asset
    TextLayer ..> Asset : font.assetId
    Transform *-- "*" AnimatableProperty
    Effect *-- "*" AnimatableProperty
    AnimatableProperty *-- "*" Keyframe
```

| Сущность | Назначение |
|---|---|
| **Project** | корень: версия формата, метаданные, настройки, ассеты, композиции |
| **Asset** | внешний ресурс: видео, изображение, аудио, шрифт, LUT; путь, отпечаток, метаданные |
| **Composition** | холст и время: размер, fps, длительность, фон, слои, маркеры |
| **Layer** | объект композиции; общие поля + содержимое по виду (`kind`) |
| **Transform** | anchor, position, scale, rotation, opacity (+ 3D-поля, P3) |
| **AnimatableProperty** | статичное значение или список keyframes |
| **Effect** | экземпляр эффекта из каталога: тип, версия, включён ли, параметры |
| **Mask** | форма, режим, растушёвка, расширение, инверсия |
| **Marker** | метка времени композиции: заметка или бит |

## 3. Проект, настройки и ассеты

### 3.1 Project

| Поле | Тип | Описание |
|---|---|---|
| `format` | `"evolion.project"` | сигнатура |
| `schemaVersion` | int | версия схемы, сейчас `1` |
| `id` | ULID | идентификатор проекта |
| `meta` | object | `name`, `createdAt`, `modifiedAt` (ISO 8601), `appVersion` |
| `settings` | ProjectSettings | раздел 3.2 |
| `assets` | Asset[] | все используемые ресурсы |
| `compositions` | Composition[] | минимум одна |
| `mainCompositionId` | ULID | что открывается и экспортируется по умолчанию |

### 3.2 ProjectSettings

| Поле | Описание | По умолчанию |
|---|---|---|
| `colorSpace` | рабочее цветовое пространство: `srgb` (Rec.709 гамма). Расширения (`rec2020-pq` и т. п.) — отдельная задача HDR | `srgb` |
| `audioSampleRate` | частота микширования | `48000` |
| `previewQuality` | `full` / `half` / `quarter` / `auto` | `auto` |
| `compositing` | пространство смешивания и эффектов: `gamma` — как в Alight Motion, `linear` — линейный свет ([ADR-0007](adr/0007-color-pipeline.md)) | `gamma` |

### 3.3 Asset

| Поле | Описание |
|---|---|
| `id` | ULID |
| `kind` | `video` · `image` · `audio` · `font` · `lut` |
| `name` | исходное имя файла |
| `uri` | `package:assets/<file>` — копия внутри пакета проекта; `media:<platform-id>` — системная медиатека; `file:<абсолютный путь>` — внешний файл |
| `fingerprint` | `size` (байты), `modifiedAt`, `hash` — xxHash первых и последних 1 МБ. Нужен для поиска перемещённых файлов (PRD PRJ-6) |
| `media` | метаданные (раздел 3.4); отсутствуют у шрифта и LUT |

**Отсутствующий ассет** не хранится как отдельное состояние: оно вычисляется при открытии.
Слой с отсутствующим ассетом остаётся в проекте, рендерится заглушкой и помечается на таймлайне.

### 3.4 Метаданные медиа

| Поле | Видео | Изобр. | Аудио |
|---|---|---|---|
| `duration` (тики) | ✓ | | ✓ |
| `width`, `height` (пиксели после поворота) | ✓ | ✓ | |
| `rotation` (0/90/180/270) | ✓ | ✓ (EXIF) | |
| `frameRate` (рациональное, номинальное) | ✓ | | |
| `variableFrameRate` (bool) | ✓ | | |
| `hasAlpha` | ✓ | ✓ | |
| `hasAudio`, `sampleRate`, `channels` | ✓ | | ✓ |
| `codec`, `container` | ✓ | | ✓ |
| `colorSpace` / `transfer` (например `bt709`/`bt709`, `bt2020`/`pq`) | ✓ | | |

## 4. Композиция и слои

### 4.1 Composition

| Поле | Описание |
|---|---|
| `id`, `name` | |
| `width`, `height` | размер холста в пикселях |
| `frameRate` | `{ num, den }` |
| `duration` | длительность в тиках; задаётся явно (PRD PRJ-1), по умолчанию — до конца последнего слоя |
| `background` | цвет фона |
| `layers` | Layer[]; **индекс 0 — верхний слой** (рисуется последним), как на таймлайне |
| `markers` | Marker[] |

Группы вкладываются **не глубже 32 уровней**: `layer.add` отказывает (`INVALID_OPERATION`), а загрузчик и рендер
не читают то, что глубже (защита от переполнения стека и памяти на чужих документах).

### 4.2 Общие поля слоя

| Поле | Описание | PRD |
|---|---|---|
| `id`, `name`, `kind` | | TL-1 |
| `label` | цвет метки на таймлайне (индекс палитры) | |
| `visible`, `locked`, `solo` | | TL-4 |
| `time` | `{ offset, in, out }` в тиках — [ADR-0003](adr/0003-layer-timing-model.md) | TL-3 |
| `parentId` | слой-родитель по трансформации в той же композиции или группе | TL-10 |
| `transform` | раздел 4.3 | MOT-1 |
| `blendMode` | `normal`, `multiply`, `screen`, `overlay`, `add`, `darken`, `lighten`, `difference`, `softLight`, `hardLight`, `colorDodge`, `colorBurn`, `hue`, `saturation`, `color`, `luminosity` | FX-3 |
| `clipToBelow` | обтравка по альфе нижнего слоя | FX-5 |
| `masks` | Mask[] | FX-4 |
| `effects` | Effect[] — стек, применяется сверху вниз | FX-1 |
| `motionBlur` | `{ enabled, shutterAngle, samples }` | MOT-9 |
| `transitionIn`, `transitionOut` | `{ type, duration, params }` — переход на краю слоя | FX-6 |

### 4.3 Transform

| Свойство | Тип значения | По умолчанию |
|---|---|---|
| `anchor` | vec2, пиксели относительно центра содержимого | `[0, 0]` |
| `position` | vec2, пиксели композиции | центр композиции |
| `scale` | vec2, 1 = 100% | `[1, 1]` |
| `rotation` | градусы, по часовой | `0` |
| `opacity` | 0…1 | `1` |
| `skew`, `skewAxis` | градусы | `0` |
| `rotationX`, `rotationY`, `positionZ` | для 3D-слоёв (P3) | `0` |

Матрица слоя: `T(position) · R(rotation) · Skew · S(scale) · T(−anchor)`; с родителем — `World = Parent.World · Local`.
Прозрачность родителя **не** наследуется (как в профессиональных редакторах), только трансформация.

### 4.4 Виды слоёв

| `kind` | Содержимое | PRD |
|---|---|---|
| `video` | `source { assetId, sourceStart, speed, reverse, freezeAt? }`, `audio { volume, pan, muted, fadeIn, fadeOut }` | TL-1, TL-11, AUD-2 |
| `image` | `source { assetId }`, `fit` (`none` / `contain` / `cover`) | TL-1 |
| `audio` | `source { assetId, sourceStart, speed }`, `audio { … }` | AUD-1 |
| `text` | `text { content, font { family, assetId?, weight, italic }, size, color, align, tracking, leading, stroke?, shadow?, background? }` | TXT-1…3 |
| `shape` | `shape { geometry, fill?, stroke? }` — раздел 4.5 | SHP-1…3 |
| `group` | `layers` (Layer[]), `collapse` | TL-9 |
| `adjustment` | только `effects` и `masks` — применяются ко всему, что ниже в той же композиции или группе | TL-15 |
| `solid` | `color`, `width`, `height` | |

Резерв под следующие релизы (в схеме v1 отсутствуют, добавляются миграцией): `drawing` (SHP-4), `camera` (MOT-12).

### 4.5 Фигуры

| `geometry.type` | Параметры (все анимируемые) |
|---|---|
| `rect` | `size` vec2, `radius` |
| `ellipse` | `size` vec2 |
| `polygon` | `points` (int, статично), `radius`, `roundness` |
| `star` | `points`, `outerRadius`, `innerRadius`, `roundness` |
| `path` | `path` — контур: `closed` + вершины `{ p, in, out }` (точка и касательные). Анимируется как значение типа path (морфинг, SHP-5) |

`fill`: `{ type: solid | linear | radial, color | stops[], start?, end? }`.
`stroke`: `{ width, color, join, cap, dash[] }`.

### 4.6 Эффекты

```json
{ "id": "…", "type": "evolion.blur.gaussian", "typeVersion": 1, "enabled": true,
  "params": { "radius": { "value": 12 } } }
```

- `type` — идентификатор из **каталога эффектов**: у каждого эффекта задан список параметров (имя, тип, диапазон, значение
  по умолчанию). Каталог один для предпросмотра и экспорта (FX-10) и описывается на шаге 03.
- `typeVersion` позволяет менять эффект, не ломая старые проекты (миграция параметров).
- Неизвестный тип эффекта не удаляется: слой помечается, эффект пропускается при рендере.

### 4.7 Маски

| Поле | Описание |
|---|---|
| `mode` | `add` · `subtract` · `intersect` |
| `inverted` | bool |
| `geometry` | как у фигуры (`rect` / `ellipse` / `path`) в координатах слоя |
| `feather`, `expansion`, `opacity` | анимируемые |

Маски применяются по порядку к альфе слоя до эффектов слоя.

### 4.8 Маркеры

`{ id, time, duration?, label, color, kind: note | beat }`. Маркеры композиции служат для привязки (snap) и
для синхронизации с битом (TL-14, AUD-5).

## 5. Анимируемые свойства

Любое анимируемое значение имеет одну из двух форм:

```json
{ "value": 0.8 }
```

```json
{ "keys": [
    { "id": "…", "t": 0,        "v": 0.0, "interp": "bezier", "ease": [0, 0, 0.58, 1] },
    { "id": "…", "t": 21168000, "v": 1.0, "interp": "linear" }
] }
```

| Поле keyframe | Описание |
|---|---|
| `t` | локальное время слоя, тики; уникально внутри свойства, отсортировано |
| `v` | значение: число, `[x, y]`, `[r, g, b, a]`, контур, строка/перечисление |
| `interp` | интерполяция **исходящего** сегмента: `hold` · `linear` · `bezier` |
| `ease` | для `bezier`: `[x1, y1, x2, y2]`, `x ∈ [0, 1]`, `y` — любое (допускает выброс) |
| `preset` | необязательное имя пресета для подписи в интерфейсе: `easeIn`, `easeOut`, `easeInOut`, `overshoot`… |
| `spatial` | для `position`: касательные траектории `{ in: [x, y], out: [x, y] }` (MOT-10) |

**Вычисление значения в момент `t`:**
1. Нет keyframes → `value`.
2. `t` до первого / после последнего → значение крайнего keyframe.
3. Между `k[i]` и `k[i+1]`: `p = (t − k[i].t) / (k[i+1].t − k[i].t)`; при `hold` → `k[i].v`; при `bezier` → `p' = ease(p)`;
   значение = `lerp(k[i].v, k[i+1].v, p')` покомпонентно (цвет — в линейном свете; контур — по вершинам при равном числе вершин).
4. Для `position` с `spatial` движение идёт по кубической кривой траектории, `p'` задаёт долю длины дуги.

**Типы значений и интерполяция:**

| Тип | Пример | Интерполяция |
|---|---|---|
| `scalar` | rotation, opacity, radius | числовая |
| `vec2` | position, scale, size | покомпонентная |
| `color` | fill, text color | в линейном свете, затем обратно в sRGB |
| `path` | контур, маска | по вершинам; при разном числе вершин — `hold` |
| `enum` / `bool` / `string` | текст, видимость, тип фигуры | только `hold` |

**Процедурная анимация (MOT-13, P2)** добавляется как модификатор свойства (`"modifiers": [{ "type": "wiggle", … }]`),
применяемый после keyframes. В схеме v1 зарезервировано имя поля `modifiers`.

## 6. Вычисление кадра (порядок)

Для момента `T` композиции:

1. Обойти слои **снизу вверх** (с конца массива к началу).
2. Для слоя: `local = T − offset` (рекурсивно через группы). Если `local ∉ [in, out)` или `visible = false` — пропустить.
3. Вычислить свойства в `local`; матрицу мира — по цепочке `parentId`.
4. Получить содержимое: кадр исходника (`source = sourceStart + local × speed`), текст, фигуру, группу (рекурсивно, в своём буфере).
5. Применить маски → эффекты слоя по порядку → motion blur.
6. Наложить на буфер композиции с `opacity`, `blendMode`, `clipToBelow`.
7. `adjustment`-слой применяет свои эффекты к текущему буферу под ним.

Аудио: все активные аудиоисточники (аудиослои и видео с аудио) микшируются с громкостью, панорамой и fade
в частоте `audioSampleRate`.

## 7. Правила целостности (валидация)

Проект или результат операции **отклоняется**, если:

| Правило | Пример нарушения |
|---|---|
| Все `id` уникальны в проекте | два слоя с одним ULID |
| Ссылки разрешаются | `parentId`, `source.assetId`, `mainCompositionId` указывают на несуществующий объект |
| Нет циклов parenting | A → B → A |
| `parentId` — в той же композиции / группе | родитель внутри другой группы |
| `in < out` | обрезка «в ноль» |
| `speed ≠ 0`, `|speed| ∈ [0.01, 100]` | |
| Keyframes одного свойства с уникальным и возрастающим `t` | |
| Значение keyframe соответствует типу свойства | строка в `opacity` |
| `ease`: `x1, x2 ∈ [0, 1]` | `[1.4, 0, 0.5, 1]` |
| Время — целое, `|t| ≤ 2^53 − 1` | `12.5` |
| Тип ассета соответствует виду слоя | видеослой ссылается на шрифт |

Мягкие предупреждения (не блокируют): отсутствующий файл ассета, неизвестный тип эффекта, keyframes вне `[in, out)`.

## 8. Хранение

### 8.1 Пакет проекта

```
<ULID>.evproj/
├── project.json        текущий снимок (источник истины)
├── journal.log         журнал операций после снимка (append-only, JSON Lines)
├── backups/            последние 10 снимков: project.<seq>.json
├── assets/             копии медиа, если пользователь выбрал «Собрать в проект»
└── cache/              миниатюры, waveform, прокси — можно удалить без потерь
```

Пакеты лежат в каталоге приложения; список проектов строится из `meta` каждого `project.json`.
Повреждение одного пакета не влияет на остальные.

### 8.2 Сохранение (атомарность, PRD PRJ-4)

1. Каждая транзакция (жест или ответ AI, раздел 9) дописывается в `journal.log` строкой
   `{ "seq": n, "tx": { "label": …, "ops": […] } }` и сбрасывается на диск. `seq` растёт на 1.
2. Снимок пишется при паузе в работе (≈ 2 с), каждые 200 транзакций и при закрытии:
   `meta.revision = seq` последней применённой транзакции → запись во временный файл → fsync → атомарное
   переименование в `project.json` → журнал обнуляется. Предыдущий снимок уходит в `backups/`.
   Если сбой случился между переименованием и обнулением журнала, при восстановлении записи с
   `seq ≤ meta.revision` просто пропускаются.
3. Во время экспорта проект не изменяется (рендер идёт по неизменяемой копии модели).

### 8.3 Восстановление (PRD S6)

1. Прочитать `project.json`; если файл повреждён — последний целый `backups/project.<seq>.json`.
2. Применить к нему транзакции из `journal.log` с `seq > meta.revision` по порядку; неполную или
   повреждённую последнюю строку отбросить.
3. Потеря — не больше одной транзакции, которую не успели записать.

### 8.4 Версии формата

- `schemaVersion` — целое. Миграции `v(n) → v(n+1)` — чистые функции над JSON, применяются цепочкой при открытии.
- Перед миграцией исходный файл сохраняется в `backups/` как `project.v<n>.json`.
- Проект **новее** приложения открывается только для чтения с предложением обновить приложение.
- Неизвестные поля в известных объектах сохраняются как есть (forward compatibility внутри одной версии).

## 9. Операции над проектом (Project Operations API)

Единственный способ изменить проект. Подробная спецификация — шаг 03; здесь фиксируется принцип и словарь.

| Группа | Операции |
|---|---|
| Проект | `project.rename`, `composition.update` (размер, fps, фон, длительность) |
| Ассеты | `asset.add`, `asset.relink`, `asset.remove` (только без ссылок) |
| Слои | `layer.add`, `layer.remove`, `layer.duplicate`, `layer.move` (offset), `layer.trim` (in/out), `layer.split`, `layer.reorder`, `layer.group`, `layer.ungroup`, `layer.setParent`, `layer.update` (имя, видимость, блокировка, blend…) |
| Анимация | `prop.set` (статичное значение), `key.set` (создать/изменить), `key.remove`, `key.move`, `key.setInterp` |
| Эффекты, маски | `effect.add`, `effect.remove`, `effect.reorder`, `effect.toggle`, `mask.add`, `mask.update`, `mask.remove` |
| Маркеры | `marker.add`, `marker.update`, `marker.remove` |

Свойства каждой операции:
- **Сериализуема** в JSON (журнал, AI, тесты).
- **Валидируется** до применения по правилам раздела 7; отклонённая операция не меняет проект.
- **Обратима:** при применении возвращает обратную операцию (undo/redo).
- **Атомарна группой:** жест или ответ AI — транзакция из нескольких операций с одной записью в истории.

Пример (ответ AI Studio — тоже просто список операций):

```json
{ "tx": "Сделать вылет заголовка", "ops": [
  { "op": "key.set", "layerId": "01JF…", "prop": "transform.position", "t": 0,        "v": [540, 2200], "interp": "bezier", "ease": [0, 0, 0.58, 1] },
  { "op": "key.set", "layerId": "01JF…", "prop": "transform.position", "t": 21168000, "v": [540, 960] }
] }
```

### 9.1 Точный формат операций (контракт ядра, версия шага 06)

Реализованы в C++ (`engine/project/src/ops.cpp`) и в `FakeEngine` (Dart) **одинаково**; поведение закреплено
контрактными тестами `apps/mobile/packages/engine_bridge/test/contract.dart`. Время — тики, `t`/`at`/`in`/`out` —
в локальном времени слоя.

| Операция | Поля | Обратная операция |
|---|---|---|
| `layer.add` | `compositionId` или `groupId`, `index`, `layer` | `layer.remove` |
| `layer.remove` | `layerId` (отказ, если слой — родитель другого) | `layer.add` на прежнее место |
| `layer.move` | `layerId`, `offset` | `layer.move` со старым `offset` |
| `layer.trim` | `layerId`, `in?`, `out?` (`in < out`) | `layer.trim` со старыми значениями |
| `prop.set` | `layerId`, `prop` (путь через точку), `value` | `prop.replace` |
| `prop.replace` | `layerId`, `prop`, `json` (свойство целиком) | `prop.replace` |
| `key.set` | `layerId`, `prop`, `keyId`, `t`, `v`, `interp?`, `ease?` | `prop.replace` |
| `key.remove` | `layerId`, `prop`, `t` | `prop.replace` |
| **`layer.split`** | `layerId`, `at` (`in < at < out`), `newIds` | `ops.batch` [`layer.remove` копии, `layer.trim` оригинала] |
| **`layer.duplicate`** | `layerId`, `newIds`, `index?` (по умолчанию — над оригиналом) | `layer.remove` копии |
| **`layer.reorder`** | `layerId`, `index` (в пределах того же контейнера) | `layer.reorder` на старый индекс |
| **`layer.update`** | `layerId`, `set`: `{ name?, visible?, locked?, label?, blendMode?, parentId? }` (`parentId: null` — снять) | `layer.update` со старыми значениями (отсутствовавшие поля → `null` = удалить) |
| **`ops.batch`** | `ops`: [операции] — применяются по порядку, атомарно | `ops.batch` из обратных в обратном порядке |

**`newIds`** — объект «старый id → новый id» для **каждого** id внутри копируемого слоя (сам слой, вложенные слои
группы, keyframes, эффекты, маски). Новые id создаёт вызывающий (UI или AI), поэтому повтор журнала детерминирован.
Ядро отклоняет операцию, если какой-то id не сопоставлен или новый id уже занят.

`layer.split`: оригинал получает `out = at`; копия (с id из `newIds`) получает `in = at` и вставляется **над**
оригиналом. Keyframes копируются целиком (время локальное — анимация остаётся на месте, ADR-0003).

`layer.update` с `locked` разрешена и для заблокированного слоя (иначе его нельзя разблокировать); остальные
изменения заблокированного слоя (`move`, `trim`, `split`) отклоняются.

### 9.2 Вычисление кадра для интерфейса

`evo_project_evaluate(project, t, out_json)` / `EvoProject.evaluate(t)` — значения всех слоёв главной композиции в
момент `t` (время композиции), в том же формате, что у тестовых векторов (`shared/project-format/vectors`):

```json
{ "t": 0, "layers": { "<layerId>": { "active": true, "local": 0, "anchor": [0,0], "position": [540,960],
  "scale": [1,1], "rotation": 0, "opacity": 1, "world": [1,0,0,1,540,960], "color": [1,1,1,1] } } }
```

Интерфейс использует его для значений свойств в точке playhead, рамки выделения и простого каркасного
предпросмотра до появления GPU-рендера.

## 10. Что осталось решить на шаге 03

Статус на 2026-11-29: пункты 1–3 решены в [EFFECTS.md](EFFECTS.md), [ADR-0007](adr/0007-color-pipeline.md) и
[ADR-0005](adr/0005-engine-owns-project-model.md); пункты 4–5 ждут экспериментов SP-4 и SP-8.

1. Каталог эффектов: список, параметры, общий для GPU-бэкендов Metal и Vulkan/GLES.
2. Цветовой конвейер: рабочее пространство (линейное?), HDR-исходники, LUT.
3. Где живёт модель: C++-ядро как источник истины и FFI-доступ из Dart (предварительно — да).
4. Формат `path` для сложных контуров и текста по контуру.
5. Прокси и кэш кадров: формат, размер, политика вытеснения.
