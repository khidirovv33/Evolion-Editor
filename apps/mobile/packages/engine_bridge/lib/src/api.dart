// The engine as seen by the app (ARCHITECTURE.md §3, ADR-0005).
// Implemented by FfiEngine (the real C++ engine) and FakeEngine (pure Dart).

import 'dart:typed_data';

/// Ticks per second (ADR-0002).
const int ticksPerSecond = 705600000;

/// Status codes of evolion_engine.h.
enum EvoStatus {
  ok(0),
  invalidArgument(1),
  notFound(2),
  invalidOperation(3),
  io(4),
  unsupportedMedia(5),
  busy(6),
  version(7),
  internal(99);

  const EvoStatus(this.code);
  final int code;

  static EvoStatus fromCode(int code) =>
      values.firstWhere((s) => s.code == code, orElse: () => internal);
}

/// Error reported by the engine. The project is unchanged when an operation
/// is rejected ([EvoStatus.invalidOperation]).
class EngineException implements Exception {
  EngineException(this.status, this.message);
  final EvoStatus status;
  final String message;

  @override
  String toString() => 'EngineException(${status.name}): $message';
}

/// Frame rate as num/den, e.g. 30000/1001.
class FrameRate {
  const FrameRate(this.num, this.den);
  final int num, den;

  double get fps => num / den;
  int get frameTicks => ticksPerSecond * den ~/ num;

  Map<String, Object> toJson() => {'num': num, 'den': den};
  static FrameRate fromJson(Map<String, dynamic> j) =>
      FrameRate(j['num'] as int, j['den'] as int);

  @override
  bool operator ==(Object other) =>
      other is FrameRate && other.num == num && other.den == den;
  @override
  int get hashCode => Object.hash(num, den);
}

/// Settings for a new project (PRJ-1).
class ProjectSettings {
  const ProjectSettings({
    required this.name,
    this.width = 1080,
    this.height = 1920,
    this.frameRate = const FrameRate(30, 1),
    this.duration = 10 * ticksPerSecond,
    this.compositing = 'gamma',
  });

  final String name;
  final int width, height;
  final FrameRate frameRate;
  final int duration;
  final String compositing;

  Map<String, Object> toJson() => {
    'name': name,
    'width': width,
    'height': height,
    'frameRate': frameRate.toJson(),
    'duration': duration,
    'compositing': compositing,
  };
}

/// Row of the home screen project list.
class ProjectSummary {
  const ProjectSummary({
    required this.path,
    required this.id,
    required this.name,
    required this.modifiedAt,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.duration,
  });

  final String path, id, name, modifiedAt;
  final int width, height, duration;
  final FrameRate frameRate;

  static ProjectSummary fromJson(Map<String, dynamic> j) => ProjectSummary(
    path: j['path'] as String,
    id: j['id'] as String,
    name: j['name'] as String,
    modifiedAt: j['modifiedAt'] as String? ?? '',
    width: j['width'] as int? ?? 0,
    height: j['height'] as int? ?? 0,
    frameRate: j['frameRate'] == null
        ? const FrameRate(30, 1)
        : FrameRate.fromJson(j['frameRate'] as Map<String, dynamic>),
    duration: j['duration'] as int? ?? 0,
  );
}

enum EngineEventType {
  projectChanged(1),
  playhead(2),
  playback(3),
  taskProgress(4),
  taskDone(5),
  taskFailed(6),
  mediaMissing(7),
  previewStats(8),
  unknown(-1);

  const EngineEventType(this.code);
  final int code;
  static EngineEventType fromCode(int code) =>
      values.firstWhere((t) => t.code == code, orElse: () => unknown);
}

class EngineEvent {
  const EngineEvent(this.type, this.data);
  final EngineEventType type;
  final Map<String, dynamic> data;
}

/// A transaction: one undo step (PROJECT_MODEL §9).
class Tx {
  const Tx(this.label, this.ops);
  final String label;
  final List<Map<String, dynamic>> ops;
  Map<String, dynamic> toJson() => {'label': label, 'ops': ops};
}

/// Values of one layer at a composition time (PROJECT_MODEL §9.2).
class EvaluatedLayer {
  const EvaluatedLayer({
    required this.active,
    required this.local,
    required this.anchor,
    required this.position,
    required this.scale,
    required this.rotation,
    required this.opacity,
    required this.world,
    this.color,
  });

  /// Visible at this time (inside in/out, visible, all parent groups active).
  final bool active;

  /// Layer-local time in ticks.
  final int local;
  final List<double> anchor, position, scale;
  final double rotation, opacity;

  /// Affine [a, b, c, d, e, f]: x' = a·x + c·y + e, y' = b·x + d·y + f.
  final List<double> world;

  /// RGBA for text and solid layers.
  final List<double>? color;

  static List<double> _nums(Object? v) => [
    for (final x in v! as List) (x as num).toDouble(),
  ];

  static EvaluatedLayer fromJson(Map<String, dynamic> j) => EvaluatedLayer(
    active: j['active'] as bool,
    local: (j['local'] as num).toInt(),
    anchor: _nums(j['anchor']),
    position: _nums(j['position']),
    scale: _nums(j['scale']),
    rotation: (j['rotation'] as num).toDouble(),
    opacity: (j['opacity'] as num).toDouble(),
    world: _nums(j['world']),
    color: j['color'] == null ? null : _nums(j['color']),
  );
}

abstract interface class EvoEngine {
  List<ProjectSummary> listProjects();
  EvoProject createProject(ProjectSettings settings);
  EvoProject openProject(String path);

  /// Engine events (project changes, playback, tasks). Broadcast.
  Stream<EngineEvent> get events;

  /// Registers a TrueType/OpenType font for text layers (ADR-0008); the app
  /// registers the bundled Inter at startup. No-op where nothing renders.
  void registerFont(String family, int weight, bool italic, Uint8List bytes);

  void dispose();
}

abstract interface class EvoProject {
  /// Whole project document (schema v1).
  Map<String, dynamic> document();

  /// One object by id (layer, asset, composition, marker…).
  Map<String, dynamic> object(String id);

  int get revision;

  /// Evaluates every layer of the main composition at composition time [t]
  /// (ticks). Keys are layer ids, including layers nested in groups.
  Map<String, EvaluatedLayer> evaluate(int t);

  /// Renders the main composition at composition time [t] (ticks) into
  /// width×height RGBA8, premultiplied alpha, sRGB, rows packed (ADR-0008).
  /// The composition is scaled to fit and centred. Null where the engine has
  /// no renderer (FakeEngine).
  Uint8List? renderFrame(int t, int width, int height);

  /// Creates a live preview texture rendered by the engine (Android). Null
  /// where unsupported (FakeEngine, desktop hosts): show a fallback instead.
  Future<PreviewSurface?> createPreview(int width, int height);

  /// Applies a transaction atomically; returns its inverse.
  /// Throws [EngineException] and leaves the project unchanged on failure.
  Map<String, dynamic> apply(Tx tx);

  void beginGesture(String label);
  void gestureApply(Map<String, dynamic> op);
  void endGesture({required bool commit});

  bool get canUndo;
  bool get canRedo;

  /// Returns the label of the undone / redone step (for the "Отменено: …" toast).
  String undo();
  String redo();

  void save();
  void close();
}

/// A Flutter texture the engine renders the composition into (ADR-0008).
/// Show it with `Texture(textureId: textureId)`. The engine re-renders on its
/// own when the document changes; the app calls [show] when the time changes.
abstract interface class PreviewSurface {
  int get textureId;

  /// Buffer size in physical pixels (keep the composition aspect ratio).
  int get width;
  int get height;
  Future<void> resize(int width, int height);

  /// Shows composition time [t] (ticks). Cheap; call every frame while
  /// playing or scrubbing.
  void show(int t);

  /// Topmost layer at ([x], [y]) in buffer pixels at the shown time, or null.
  String? hitTest(double x, double y);

  Future<void> dispose();
}
