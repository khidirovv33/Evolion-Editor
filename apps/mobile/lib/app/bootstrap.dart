import 'dart:io';

import 'package:engine_bridge/engine_bridge.dart';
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
    return EngineChoice(engine, real: true);
  } catch (e, s) {
    Log.warning(
      'engine',
      'native engine unavailable, using demo engine: ${e.runtimeType}',
    );
    Log.debug('engine', '$e\n$s');
    return EngineChoice(FakeEngine(), real: false);
  }
}
