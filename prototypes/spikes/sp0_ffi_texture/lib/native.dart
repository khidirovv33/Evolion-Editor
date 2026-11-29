// Dart side of SP-0. Bindings are hand-written (5 functions); the product will
// generate them with ffigen from the engine's C header.

import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';

final DynamicLibrary _lib = DynamicLibrary.open('libevolion_sp0.so');

final _initDartApi = _lib
    .lookupFunction<
      IntPtr Function(Pointer<Void>),
      int Function(Pointer<Void>)
    >('sp0_init_dart_api');
final _start = _lib.lookupFunction<Void Function(Int64), void Function(int)>(
  'sp0_start',
);
final _stop = _lib.lookupFunction<Void Function(), void Function()>('sp0_stop');
final _setLayers = _lib
    .lookupFunction<Void Function(Int32), void Function(int)>('sp0_set_layers');

/// Leaf call: no safepoint transition, the cheapest FFI call possible.
final _noop = _lib.lookupFunction<Int32 Function(Int32), int Function(int)>(
  'sp0_noop',
  isLeaf: true,
);

/// One-second stats window reported by the render thread.
class RenderStats {
  RenderStats(Float64List v)
    : fps = v[0],
      cpuAvgMs = v[1],
      cpuP95Ms = v[2],
      missedVsync = v[3].round(),
      layers = v[4].round(),
      width = v[5].round(),
      height = v[6].round(),
      totalFrames = v[7].round(),
      vsyncMs = v[8];

  final double fps, cpuAvgMs, cpuP95Ms, vsyncMs;
  final int missedVsync, layers, width, height, totalFrames;
}

class NativeRenderer {
  static const _channel = MethodChannel('evolion/sp0');
  final ReceivePort _port = ReceivePort('sp0-stats');
  bool _apiReady = false;

  Stream<RenderStats> get stats =>
      _port.cast<Float64List>().map(RenderStats.new);

  Future<int> createTexture(int width, int height) async =>
      await _channel.invokeMethod<int>('createTexture', {
        'width': width,
        'height': height,
      }) ??
      -1;

  Future<void> releaseTexture() => _channel.invokeMethod('releaseTexture');

  void start() {
    if (!_apiReady) {
      final rc = _initDartApi(NativeApi.initializeApiDLData);
      if (rc != 0) throw StateError('Dart_InitializeApiDL failed: $rc');
      _apiReady = true;
    }
    _start(_port.sendPort.nativePort);
  }

  void stop() => _stop();

  void setLayers(int n) => _setLayers(n);

  /// Average cost of one Dart -> C call, in nanoseconds.
  double benchmarkFfi({int calls = 1000000}) {
    var acc = 0;
    // Warm-up so the JIT/AOT path is hot.
    for (var i = 0; i < 10000; i++) {
      acc = _noop(acc);
    }
    final sw = Stopwatch()..start();
    for (var i = 0; i < calls; i++) {
      acc = _noop(acc);
    }
    sw.stop();
    if (acc < 0) throw StateError('unreachable');
    return sw.elapsedMicroseconds * 1000 / calls;
  }

  void dispose() {
    stop();
    _port.close();
  }
}
