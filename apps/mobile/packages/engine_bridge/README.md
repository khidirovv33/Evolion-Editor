# engine_bridge

Мост между приложением Evolion и C++-ядром ([ADR-0005](../../../../docs/architecture/adr/0005-engine-owns-project-model.md)).

| Что | Назначение |
|---|---|
| `EvoEngine`, `EvoProject` | API, которым пользуется приложение |
| `FfiEngine` | настоящее ядро через `dart:ffi` (`libevolion_engine.so` / `.dll`) |
| `FakeEngine` | ядро в памяти с той же семантикой — для разработки экранов и виджет-тестов |

Контрактные тесты (`test/contract.dart`) прогоняются на обеих реализациях, чтобы `FakeEngine` не расходился с ядром.

```bash
flutter test
```

С настоящим ядром (собрать DLL: `cmake -S engine -B engine/build-shared -DEVO_SHARED=ON`):

```bash
EVO_ENGINE_LIB=../../../../engine/build-shared/libevolion_engine.dll flutter test
```
