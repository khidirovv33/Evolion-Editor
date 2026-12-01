import 'dart:io';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'log.dart';

/// Engine chosen at start-up.
class EngineChoice {
  const EngineChoice(this.engine, {required this.real});
  final EvoEngine engine;
  final bool real;
}

/// Loads the native engine; falls back to the in-memory demo engine when the
/// library is missing (desktop/web runs, tests) or fails to start.
Future<EngineChoice> loadEngine() async {
  try {
    final support = await getApplicationSupportDirectory();
    final projects = Directory(
      '${support.path}${Platform.pathSeparator}projects',
    );
    final cache = await getApplicationCacheDirectory();
    final engine = FfiEngine.open(
      projectsDir: projects.path,
      cacheDir: cache.path,
    );
    Log.info('engine', 'native engine loaded (API v$engineApiVersion)');
    await registerBundledFonts(engine);
    return EngineChoice(engine, real: true);
  } catch (e, s) {
    Log.warning(
      'engine',
      'native engine unavailable, using demo engine: ${e.runtimeType}',
    );
    Log.debug('engine', '$e\n$s');
    final engine = FakeEngine();
    await registerBundledFonts(engine);
    return EngineChoice(engine, real: false);
  }
}

/// Fonts shipped with the app that text layers can use (ADR-0008):
/// (family, weight, italic, asset key). Inter is a variable font; the engine
/// gets it once as the regular face.
const bundledFonts = [
  ('Inter', 400, false, 'packages/evolion_ui/fonts/Inter-Variable.ttf'),
];

/// Registers [bundledFonts] with [engine]. A font that fails to load or
/// register is logged and skipped: text then falls back in the engine.
Future<void> registerBundledFonts(
  EvoEngine engine, {
  AssetBundle? bundle,
}) async {
  final assets = bundle ?? rootBundle;
  for (final (family, weight, italic, key) in bundledFonts) {
    try {
      final data = await assets.load(key);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      engine.registerFont(family, weight, italic, bytes);
    } catch (e) {
      Log.warning('engine', 'font $family not registered: ${e.runtimeType}');
    }
  }
}
