# Формат проекта Evolion (schema v1)

Описание модели: [docs/architecture/PROJECT_MODEL.md](../../docs/architecture/PROJECT_MODEL.md).

| Путь | Что это |
|---|---|
| `schema/project.schema.json` | JSON Schema 2020-12 для `project.json` |
| `validate.mjs` | эталонный валидатор: схема + смысловые правила (уникальные id, ссылки, циклы parenting, порядок keyframes, `in < out`) |
| `examples/trailer.evproj/` | пример проекта: группа, parenting, Bezier-easing, эффекты, корректирующий слой, градиент, маркеры |
| `test/` | тесты валидатора, включая намеренно сломанные проекты |

Время — целые тики, 1 тик = 1/705 600 000 секунды ([ADR-0002](../../docs/architecture/adr/0002-time-representation.md)).

```bash
npm install
```

```bash
npm test
```

```bash
node validate.mjs path/to/project.json
```
