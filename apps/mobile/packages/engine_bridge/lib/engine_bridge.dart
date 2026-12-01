/// Bridge between the Evolion app and its C++ engine (ADR-0005).
///
/// * [EvoEngine] / [EvoProject] — the API the app codes against.
/// * [FfiEngine] — the real engine through dart:ffi.
/// * [FakeEngine] — in-memory engine with the same semantics, for UI work and tests.
library;

export 'src/api.dart';
export 'src/fake_engine.dart';
export 'src/ffi_engine.dart' show FfiEngine, engineApiVersion;
