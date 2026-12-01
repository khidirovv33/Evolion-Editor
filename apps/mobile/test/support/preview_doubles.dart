import 'dart:async';
import 'dart:typed_data';

import 'package:engine_bridge/engine_bridge.dart';

/// PreviewSurface that records what the app asks of it.
class FakePreviewSurface implements PreviewSurface {
  FakePreviewSurface(this.width, this.height, {this.textureId = 42});

  @override
  final int textureId;
  @override
  int width;
  @override
  int height;

  final List<int> shown = [];
  final List<(int, int)> resizes = [];
  final List<(double, double)> hits = [];
  String? hitResult;
  bool disposed = false;

  @override
  Future<void> resize(int width, int height) async {
    resizes.add((width, height));
    this.width = width;
    this.height = height;
  }

  @override
  void show(int t) => shown.add(t);

  @override
  String? hitTest(double x, double y) {
    hits.add((x, y));
    return hitResult;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

/// EvoProject that delegates to a FakeEngine project but hands out a
/// [FakePreviewSurface] from [createPreview].
class PreviewProject implements EvoProject {
  PreviewProject(this.inner, this.engine);
  final EvoProject inner;
  final PreviewEngine engine;

  @override
  Future<PreviewSurface?> createPreview(int width, int height) {
    engine.creates.add((width, height));
    final gate = engine.gate;
    if (gate != null) return gate.future;
    if (!engine.supported) return Future.value();
    final s = FakePreviewSurface(width, height);
    engine.surfaces.add(s);
    return Future.value(s);
  }

  @override
  Uint8List? renderFrame(int t, int width, int height) =>
      inner.renderFrame(t, width, height);
  @override
  Map<String, dynamic> document() => inner.document();
  @override
  Map<String, dynamic> object(String id) => inner.object(id);
  @override
  int get revision => inner.revision;
  @override
  Map<String, EvaluatedLayer> evaluate(int t) => inner.evaluate(t);
  @override
  Map<String, dynamic> apply(Tx tx) => inner.apply(tx);
  @override
  void beginGesture(String label) => inner.beginGesture(label);
  @override
  void gestureApply(Map<String, dynamic> op) => inner.gestureApply(op);
  @override
  void endGesture({required bool commit}) => inner.endGesture(commit: commit);
  @override
  bool get canUndo => inner.canUndo;
  @override
  bool get canRedo => inner.canRedo;
  @override
  String undo() => inner.undo();
  @override
  String redo() => inner.redo();
  @override
  void save() => inner.save();
  @override
  void close() => inner.close();
}

/// FakeEngine wrapper whose projects support a live preview and which
/// records registered fonts.
class PreviewEngine implements EvoEngine {
  PreviewEngine({this.supported = true});
  final FakeEngine inner = FakeEngine();

  /// False: createPreview returns null (like FakeEngine).
  bool supported;

  /// When set, createPreview waits for this completer.
  Completer<PreviewSurface?>? gate;

  final List<(int, int)> creates = [];
  final List<FakePreviewSurface> surfaces = [];
  final List<(String, int, bool, int)> fonts = [];

  @override
  List<ProjectSummary> listProjects() => inner.listProjects();
  @override
  EvoProject createProject(ProjectSettings settings) =>
      PreviewProject(inner.createProject(settings), this);
  @override
  EvoProject openProject(String path) =>
      PreviewProject(inner.openProject(path), this);
  @override
  Stream<EngineEvent> get events => inner.events;
  @override
  void registerFont(String family, int weight, bool italic, Uint8List bytes) =>
      fonts.add((family, weight, italic, bytes.length));
  @override
  void dispose() => inner.dispose();
}
