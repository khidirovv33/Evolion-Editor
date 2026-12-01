// Real engine through dart:ffi (shared/engine-api/evolion_engine.h).
// Bindings are hand-written for the functions implemented in step 05; they
// will be generated with ffigen once the API settles.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'api.dart';
import 'preview_channel.dart';

final class _EngineConfig extends Struct {
  @Uint32()
  external int structSize;
  external Pointer<Utf8> cacheDir;
  external Pointer<Utf8> projectsDir;
  @Int32()
  external int deviceClass;
  @Int32()
  external int logLevel;
}

typedef _StatusFn = Int32 Function(Pointer<Void>);
typedef _StatusFnD = int Function(Pointer<Void>);

class _Bindings {
  _Bindings(DynamicLibrary lib)
    : apiVersion = lib.lookupFunction<Uint32 Function(), int Function()>(
        'evo_api_version',
      ),
      lastError = lib
          .lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>(
            'evo_last_error',
          ),
      free = lib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('evo_free'),
      engineCreate = lib
          .lookupFunction<
            Int32 Function(Pointer<_EngineConfig>, Pointer<Pointer<Void>>),
            int Function(Pointer<_EngineConfig>, Pointer<Pointer<Void>>)
          >('evo_engine_create'),
      engineDestroy = lib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('evo_engine_destroy'),
      dartInitApi = lib
          .lookupFunction<
            IntPtr Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('evo_dart_init_api'),
      setDartPort = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int64),
            int Function(Pointer<Void>, int)
          >('evo_set_dart_port'),
      projectCreate = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Pointer<Void>>,
            ),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Void>>)
          >('evo_project_create'),
      projectOpen = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Pointer<Void>>,
              Pointer<Pointer<Utf8>>,
            ),
            int Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Pointer<Void>>,
              Pointer<Pointer<Utf8>>,
            )
          >('evo_project_open'),
      projectClose = lib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('evo_project_close'),
      projectSave = lib.lookupFunction<_StatusFn, _StatusFnD>(
        'evo_project_save',
      ),
      projectRevision = lib
          .lookupFunction<
            Int64 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('evo_project_revision'),
      projectGetJson = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Pointer<Utf8>>,
            ),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Utf8>>)
          >('evo_project_get_json'),
      projectEvaluate = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int64, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, int, Pointer<Pointer<Utf8>>)
          >('evo_project_evaluate'),
      listProjects = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, Pointer<Pointer<Utf8>>)
          >('evo_list_projects'),
      applyTx = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Pointer<Pointer<Utf8>>,
            ),
            int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Utf8>>)
          >('evo_apply_tx'),
      gestureBegin = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('evo_gesture_begin'),
      gestureApply = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Utf8>),
            int Function(Pointer<Void>, Pointer<Utf8>)
          >('evo_gesture_apply'),
      gestureEnd = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int32),
            int Function(Pointer<Void>, int)
          >('evo_gesture_end'),
      canUndo = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('evo_can_undo'),
      canRedo = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('evo_can_redo'),
      undo = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, Pointer<Pointer<Utf8>>)
          >('evo_undo'),
      redo = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, Pointer<Pointer<Utf8>>)
          >('evo_redo'),
      registerFont = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Utf8>,
              Int32,
              Int32,
              Pointer<Uint8>,
              Size,
            ),
            int Function(
              Pointer<Void>,
              Pointer<Utf8>,
              int,
              int,
              Pointer<Uint8>,
              int,
            )
          >('evo_engine_register_font'),
      renderFrame = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Int64,
              Int32,
              Int32,
              Pointer<Uint8>,
              Size,
            ),
            int Function(Pointer<Void>, int, int, int, Pointer<Uint8>, int)
          >('evo_render_frame'),
      seek = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int64, Int32),
            int Function(Pointer<Void>, int, int)
          >('evo_seek'),
      playhead = lib
          .lookupFunction<
            Int64 Function(Pointer<Void>),
            int Function(Pointer<Void>)
          >('evo_playhead'),
      previewHitTest = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Float, Float, Pointer<Pointer<Utf8>>),
            int Function(Pointer<Void>, double, double, Pointer<Pointer<Utf8>>)
          >('evo_preview_hit_test');

  final int Function() apiVersion;
  final Pointer<Utf8> Function() lastError;
  final void Function(Pointer<Void>) free;
  final int Function(Pointer<_EngineConfig>, Pointer<Pointer<Void>>)
  engineCreate;
  final void Function(Pointer<Void>) engineDestroy;
  final int Function(Pointer<Void>) dartInitApi;
  final int Function(Pointer<Void>, int) setDartPort;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Void>>)
  projectCreate;
  final int Function(
    Pointer<Void>,
    Pointer<Utf8>,
    Pointer<Pointer<Void>>,
    Pointer<Pointer<Utf8>>,
  )
  projectOpen;
  final void Function(Pointer<Void>) projectClose;
  final int Function(Pointer<Void>) projectSave;
  final int Function(Pointer<Void>) projectRevision;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Utf8>>)
  projectGetJson;
  final int Function(Pointer<Void>, int, Pointer<Pointer<Utf8>>)
  projectEvaluate;
  final int Function(Pointer<Void>, Pointer<Pointer<Utf8>>) listProjects;
  final int Function(Pointer<Void>, Pointer<Utf8>, Pointer<Pointer<Utf8>>)
  applyTx;
  final int Function(Pointer<Void>, Pointer<Utf8>) gestureBegin;
  final int Function(Pointer<Void>, Pointer<Utf8>) gestureApply;
  final int Function(Pointer<Void>, int) gestureEnd;
  final int Function(Pointer<Void>) canUndo;
  final int Function(Pointer<Void>) canRedo;
  final int Function(Pointer<Void>, Pointer<Pointer<Utf8>>) undo;
  final int Function(Pointer<Void>, Pointer<Pointer<Utf8>>) redo;
  final int Function(
    Pointer<Void>,
    Pointer<Utf8>,
    int,
    int,
    Pointer<Uint8>,
    int,
  )
  registerFont;
  final int Function(Pointer<Void>, int, int, int, Pointer<Uint8>, int)
  renderFrame;
  final int Function(Pointer<Void>, int, int) seek;
  final int Function(Pointer<Void>) playhead;
  final int Function(Pointer<Void>, double, double, Pointer<Pointer<Utf8>>)
  previewHitTest;
}

/// Expected C API version (EVO_API_VERSION).
const int engineApiVersion = 1;

class FfiEngine implements EvoEngine {
  FfiEngine._(this._b, this._handle) {
    _port.listen(_onEvent);
    _check(_b.setDartPort(_handle, _port.sendPort.nativePort));
  }

  /// Loads the native library and creates an engine.
  /// [libraryPath] defaults to the platform library name.
  factory FfiEngine.open({
    required String projectsDir,
    String? cacheDir,
    String? libraryPath,
  }) {
    final lib = libraryPath != null
        ? DynamicLibrary.open(libraryPath)
        : Platform.isIOS || Platform.isMacOS
        ? DynamicLibrary.process()
        : DynamicLibrary.open(
            Platform.isWindows ? 'evolion_engine.dll' : 'libevolion_engine.so',
          );
    final b = _Bindings(lib);
    final version = b.apiVersion();
    if (version != engineApiVersion) {
      throw EngineException(
        EvoStatus.version,
        'engine API $version, bridge expects $engineApiVersion',
      );
    }
    if (!_dartApiReady) {
      if (b.dartInitApi(NativeApi.initializeApiDLData) != 0) {
        throw EngineException(
          EvoStatus.internal,
          'Dart_InitializeApiDL failed',
        );
      }
      _dartApiReady = true;
    }
    return using((arena) {
      final cfg = arena<_EngineConfig>();
      cfg.ref
        ..structSize = sizeOf<_EngineConfig>()
        ..projectsDir = projectsDir.toNativeUtf8(allocator: arena)
        ..cacheDir = cacheDir == null
            ? nullptr
            : cacheDir.toNativeUtf8(allocator: arena)
        ..deviceClass = 0
        ..logLevel = 0;
      final out = arena<Pointer<Void>>();
      final status = b.engineCreate(cfg, out);
      if (status != 0) {
        throw EngineException(
          EvoStatus.fromCode(status),
          b.lastError().toDartString(),
        );
      }
      return FfiEngine._(b, out.value);
    });
  }

  static bool _dartApiReady = false;

  final _Bindings _b;
  final Pointer<Void> _handle;
  final _port = ReceivePort('evolion-engine-events');
  final _events = StreamController<EngineEvent>.broadcast();

  @override
  Stream<EngineEvent> get events => _events.stream;

  void _onEvent(dynamic message) {
    if (message is List && message.length == 2) {
      _events.add(
        EngineEvent(
          EngineEventType.fromCode(message[0] as int),
          jsonDecode(message[1] as String) as Map<String, dynamic>,
        ),
      );
    }
  }

  void _check(int status) {
    if (status != 0) {
      throw EngineException(
        EvoStatus.fromCode(status),
        _b.lastError().toDartString(),
      );
    }
  }

  /// Takes ownership of an engine-allocated string.
  String _take(Pointer<Utf8> p) {
    if (p == nullptr) return '';
    final s = p.toDartString();
    _b.free(p.cast());
    return s;
  }

  @override
  List<ProjectSummary> listProjects() => using((arena) {
    final out = arena<Pointer<Utf8>>();
    _check(_b.listProjects(_handle, out));
    return (jsonDecode(_take(out.value)) as List)
        .map((e) => ProjectSummary.fromJson(e as Map<String, dynamic>))
        .toList();
  });

  @override
  EvoProject createProject(ProjectSettings settings) => using((arena) {
    final out = arena<Pointer<Void>>();
    _check(
      _b.projectCreate(
        _handle,
        jsonEncode(settings.toJson()).toNativeUtf8(allocator: arena),
        out,
      ),
    );
    return _FfiProject(this, out.value);
  });

  @override
  EvoProject openProject(String path) => using((arena) {
    final out = arena<Pointer<Void>>();
    final report = arena<Pointer<Utf8>>();
    _check(
      _b.projectOpen(_handle, path.toNativeUtf8(allocator: arena), out, report),
    );
    _take(report.value);
    return _FfiProject(this, out.value);
  });

  @override
  void registerFont(String family, int weight, bool italic, Uint8List bytes) {
    if (bytes.isEmpty) {
      throw EngineException(EvoStatus.invalidArgument, 'font data is empty');
    }
    final data = malloc<Uint8>(bytes.length);
    try {
      data.asTypedList(bytes.length).setAll(0, bytes);
      using(
        (arena) => _check(
          _b.registerFont(
            _handle,
            family.toNativeUtf8(allocator: arena),
            weight,
            italic ? 1 : 0,
            data,
            bytes.length,
          ),
        ),
      );
    } finally {
      malloc.free(data);
    }
  }

  @override
  void dispose() {
    _b.engineDestroy(_handle);
    _port.close();
    _events.close();
  }
}

class _FfiProject implements EvoProject {
  _FfiProject(this._e, this._handle);

  final FfiEngine _e;
  Pointer<Void> _handle;
  _Bindings get _b => _e._b;

  Pointer<Void> get _h {
    if (_handle == nullptr) {
      throw EngineException(EvoStatus.invalidArgument, 'project is closed');
    }
    return _handle;
  }

  Map<String, dynamic> _getJson(String? id) => using((arena) {
    final out = arena<Pointer<Utf8>>();
    _e._check(
      _b.projectGetJson(
        _h,
        id == null ? nullptr : id.toNativeUtf8(allocator: arena),
        out,
      ),
    );
    return jsonDecode(_e._take(out.value)) as Map<String, dynamic>;
  });

  @override
  Map<String, dynamic> document() => _getJson(null);

  @override
  Map<String, dynamic> object(String id) => _getJson(id);

  @override
  int get revision => _b.projectRevision(_h);

  @override
  Uint8List? renderFrame(int t, int width, int height) {
    if (width <= 0 || height <= 0 || width > 8192 || height > 8192) {
      throw EngineException(EvoStatus.invalidArgument, 'bad frame size');
    }
    final size = width * height * 4;
    final buffer = malloc<Uint8>(size);
    try {
      _e._check(_b.renderFrame(_h, t, width, height, buffer, width * 4));
      return Uint8List.fromList(buffer.asTypedList(size));
    } finally {
      malloc.free(buffer);
    }
  }

  final _previews = <ChannelPreviewSurface>{};

  /// Android only: a SurfaceProducer texture the engine renders into
  /// (preview_channel.dart). Null elsewhere. Dispose it before [close].
  @override
  Future<PreviewSurface?> createPreview(int width, int height) async {
    if (!Platform.isAndroid) return null;
    final project = _h;
    // Creates the engine-side preview (and keeps the shown time), so the
    // surface Kotlin attaches right away is accepted.
    _e._check(_b.seek(project, _b.playhead(project), 1));
    final surface = await createChannelPreview(
      projectAddress: project.address,
      width: width,
      height: height,
      projectOpen: () => _handle != nullptr,
      calls: PreviewEngineCalls(
        seek: (t) => _e._check(_b.seek(_h, t, 1)),
        hitTest: _hitTest,
      ),
      onDisposed: _previews.remove,
    );
    if (_handle == nullptr) {
      // Closed while the texture was being created: no detach for a closed
      // (possibly reused) project address.
      await surface.disposeForClose();
      return null;
    }
    _previews.add(surface);
    return surface;
  }

  String? _hitTest(double x, double y) => using((arena) {
    final out = arena<Pointer<Utf8>>();
    final status = _b.previewHitTest(_h, x, y, out);
    // No surface attached yet: nothing to hit.
    if (status == EvoStatus.invalidOperation.code) return null;
    _e._check(status);
    final id = _e._take(out.value);
    return id.isEmpty ? null : id;
  });

  @override
  Map<String, EvaluatedLayer> evaluate(int t) => using((arena) {
    final out = arena<Pointer<Utf8>>();
    _e._check(_b.projectEvaluate(_h, t, out));
    final j = jsonDecode(_e._take(out.value)) as Map<String, dynamic>;
    return (j['layers'] as Map<String, dynamic>).map(
      (id, l) =>
          MapEntry(id, EvaluatedLayer.fromJson(l as Map<String, dynamic>)),
    );
  });

  @override
  Map<String, dynamic> apply(Tx tx) => using((arena) {
    final out = arena<Pointer<Utf8>>();
    _e._check(
      _b.applyTx(
        _h,
        jsonEncode(tx.toJson()).toNativeUtf8(allocator: arena),
        out,
      ),
    );
    return jsonDecode(_e._take(out.value)) as Map<String, dynamic>;
  });

  @override
  void beginGesture(String label) => using(
    (arena) =>
        _e._check(_b.gestureBegin(_h, label.toNativeUtf8(allocator: arena))),
  );

  @override
  void gestureApply(Map<String, dynamic> op) => using(
    (arena) => _e._check(
      _b.gestureApply(_h, jsonEncode(op).toNativeUtf8(allocator: arena)),
    ),
  );

  @override
  void endGesture({required bool commit}) =>
      _e._check(_b.gestureEnd(_h, commit ? 1 : 0));

  @override
  bool get canUndo => _b.canUndo(_h) != 0;
  @override
  bool get canRedo => _b.canRedo(_h) != 0;

  String _step(int Function(Pointer<Void>, Pointer<Pointer<Utf8>>) fn) =>
      using((arena) {
        final out = arena<Pointer<Utf8>>();
        _e._check(fn(_h, out));
        return _e._take(out.value);
      });

  @override
  String undo() => _step(_b.undo);
  @override
  String redo() => _step(_b.redo);

  @override
  void save() => _e._check(_b.projectSave(_h));

  @override
  void close() {
    if (_handle == nullptr) return;
    // Previews still open: release their textures. The engine ignores the
    // late detach from Kotlin once the project is closed.
    for (final p in _previews.toList()) {
      unawaited(
        p.disposeForClose().catchError((Object e) {
          // Engine teardown: the channel may already be gone.
        }),
      );
    }
    _previews.clear();
    _b.projectClose(_handle);
    _handle = nullptr;
  }
}
