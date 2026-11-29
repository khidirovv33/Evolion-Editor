import 'dart:io';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

import 'contract.dart';

/// Path of the native engine built for the host, e.g.
/// `engine/build-shared/libevolion_engine.dll`. Set EVO_ENGINE_LIB to run
/// the contract against the real engine.
final String? _nativeLib = Platform.environment['EVO_ENGINE_LIB'];

void main() {
  runContract('FakeEngine', FakeEngine.new);

  final nativeLib = _nativeLib;
  if (nativeLib != null && File(nativeLib).existsSync()) {
    var n = 0;
    final root = Directory.systemTemp.createTempSync('evolion_ffi_');
    runContract(
      'FfiEngine',
      () => FfiEngine.open(
        projectsDir: '${root.path}${Platform.pathSeparator}p${n++}',
        libraryPath: nativeLib,
      ),
    );
  } else {
    test(
      'FfiEngine contract (skipped: set EVO_ENGINE_LIB to the native library)',
      () {},
      skip: true,
    );
  }
}
