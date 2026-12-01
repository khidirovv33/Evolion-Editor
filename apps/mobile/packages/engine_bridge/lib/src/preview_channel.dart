// Live preview texture on Android (ADR-0008).
//
// The texture is a Flutter SurfaceProducer created by PreviewPlugin.kt over
// the "evolion/preview" channel; the engine's preview thread renders into it.
// Per-frame calls (show, hitTest) go straight to the engine through FFI — the
// channel is only used to create, resize and dispose the texture.
import 'package:flutter/services.dart';

import 'api.dart';

/// Channel shared with apps/mobile/android/.../PreviewPlugin.kt.
const MethodChannel previewChannel = MethodChannel('evolion/preview');

/// Engine calls a [ChannelPreviewSurface] needs; bound to one project by
/// ffi_engine.dart.
class PreviewEngineCalls {
  const PreviewEngineCalls({required this.seek, required this.hitTest});

  /// evo_seek(project, t, exact = 1).
  final void Function(int t) seek;

  /// evo_preview_hit_test in buffer pixels; null when nothing is hit.
  final String? Function(double x, double y) hitTest;
}

/// Creates the texture for the engine project at [projectAddress]
/// (evo_project*). The engine-side preview must already exist (the caller
/// seeks first), so the surface can be attached immediately.
Future<ChannelPreviewSurface> createChannelPreview({
  required int projectAddress,
  required int width,
  required int height,
  required PreviewEngineCalls calls,
  required bool Function() projectOpen,
  void Function(ChannelPreviewSurface)? onDisposed,
}) async {
  if (width <= 0 || height <= 0) {
    throw EngineException(EvoStatus.invalidArgument, 'bad preview size');
  }
  final id = await previewChannel.invokeMethod<int>('create', {
    'project': projectAddress,
    'width': width,
    'height': height,
  });
  if (id == null) {
    throw EngineException(EvoStatus.internal, 'preview texture not created');
  }
  return ChannelPreviewSurface._(
    id,
    width,
    height,
    calls,
    projectOpen,
    onDisposed,
  );
}

class ChannelPreviewSurface implements PreviewSurface {
  ChannelPreviewSurface._(
    this.textureId,
    this._width,
    this._height,
    this._calls,
    this._projectOpen,
    this._onDisposed,
  );

  @override
  final int textureId;
  int _width, _height;
  final PreviewEngineCalls _calls;
  final bool Function() _projectOpen;
  final void Function(ChannelPreviewSurface)? _onDisposed;
  bool _disposed = false;

  bool get _live => !_disposed && _projectOpen();

  @override
  int get width => _width;
  @override
  int get height => _height;

  /// Keeps [textureId]: only the producer's buffer size changes.
  @override
  Future<void> resize(int width, int height) async {
    if (_disposed) return;
    if (width <= 0 || height <= 0) {
      throw EngineException(EvoStatus.invalidArgument, 'bad preview size');
    }
    if (width == _width && height == _height) return;
    await previewChannel.invokeMethod<void>('resize', {
      'textureId': textureId,
      'width': width,
      'height': height,
    });
    // After the round trip: until Kotlin re-attaches, the engine hit-tests
    // against the old size.
    _width = width;
    _height = height;
  }

  /// Safe at any time, also before the first frame; a no-op once disposed or
  /// after the project was closed.
  @override
  void show(int t) {
    if (_live) _calls.seek(t);
  }

  /// Null outside the buffer, when nothing is hit, or once disposed.
  @override
  String? hitTest(double x, double y) {
    if (!_live) return null;
    if (!(x >= 0 && y >= 0 && x < _width && y < _height)) return null;
    return _calls.hitTest(x, y);
  }

  @override
  Future<void> dispose() => _dispose(detach: true);

  /// Used when the project closes: the engine-side preview dies with the
  /// project, so Kotlin must not send a detach for this (possibly reused)
  /// project address afterwards.
  Future<void> disposeForClose() => _dispose(detach: false);

  Future<void> _dispose({required bool detach}) async {
    if (_disposed) return;
    _disposed = true;
    _onDisposed?.call(this);
    await previewChannel.invokeMethod<void>('dispose', {
      'textureId': textureId,
      'detach': detach,
    });
  }
}
