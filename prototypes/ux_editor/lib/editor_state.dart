import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'model.dart';

enum EditorPanel { none, add, transform, animation, curve, text, shape }

enum KeyState { notAnimated, animated, onKey }

/// All edits go through [edit] / [beginEdit] so undo/redo sees every change.
/// This mirrors the future Project Operations API (PRD AI-0) in miniature.
class EditorState extends ChangeNotifier {
  EditorState(this.project);

  Project project;
  int playhead = 0;
  String? selectedId;
  bool playing = false;
  double pxPerSecond = 90;
  bool snapping = true;
  EditorPanel panel = EditorPanel.none;
  Prop curveProp = Prop.posY;

  final List<_Snapshot> _undo = [];
  final List<_Snapshot> _redo = [];
  static const _historyLimit = 100;

  String? toast;
  int toastSeq = 0;

  // ---------------------------------------------------------------- basics

  Layer? get selected => project.byId(selectedId);

  int get halfFrame => project.frameUs ~/ 2;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void _toast(String msg) {
    toast = msg;
    toastSeq++;
  }

  void beginEdit(String label) {
    _undo.add(_Snapshot(project.copy(), selectedId, label));
    if (_undo.length > _historyLimit) _undo.removeAt(0);
    _redo.clear();
  }

  void edit(String label, void Function() change) {
    beginEdit(label);
    change();
    notifyListeners();
  }

  void touch() => notifyListeners();

  void undo() {
    if (_undo.isEmpty) return;
    final s = _undo.removeLast();
    _redo.add(_Snapshot(project.copy(), selectedId, s.label));
    project = s.project;
    selectedId = project.byId(s.selectedId) != null ? s.selectedId : null;
    _toast('Отменено: ${s.label}');
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    _undo.add(_Snapshot(project.copy(), selectedId, s.label));
    project = s.project;
    selectedId = project.byId(s.selectedId) != null ? s.selectedId : null;
    _toast('Повторено: ${s.label}');
    notifyListeners();
  }

  // -------------------------------------------------------------- playback

  void seek(int t) {
    playhead = t.clamp(0, project.duration);
    notifyListeners();
  }

  void seekFrames(int frames) => seek(playhead + frames * project.frameUs);

  void togglePlay() {
    if (!playing && playhead >= project.duration) playhead = 0;
    playing = !playing;
    notifyListeners();
  }

  void advance(int deltaUs) {
    if (!playing) return;
    var t = playhead + deltaUs;
    if (t >= project.duration) {
      t = project.duration;
      playing = false;
    }
    playhead = t;
    notifyListeners();
  }

  // ------------------------------------------------------------- selection

  void select(String? id) {
    selectedId = id;
    if (id == null) {
      panel = EditorPanel.none;
    } else if (panel == EditorPanel.add) {
      panel = EditorPanel.none;
    }
    notifyListeners();
  }

  void openPanel(EditorPanel p) {
    panel = p;
    notifyListeners();
  }

  void openCurve(Prop p) {
    curveProp = p;
    panel = EditorPanel.curve;
    notifyListeners();
  }

  // ------------------------------------------------------------ properties

  int _local(Layer l) => playhead - l.start;

  KeyState keyState(Prop p) {
    final l = selected;
    if (l == null) return KeyState.notAnimated;
    final ap = l.props[p]!;
    if (!ap.animated) return KeyState.notAnimated;
    return ap.keyAt(_local(l), tolerance: halfFrame) != null
        ? KeyState.onKey
        : KeyState.animated;
  }

  /// Live change during a gesture. Call [beginEdit] once before the gesture.
  void setPropLive(Layer l, Prop p, double v) {
    if (l.locked) return;
    l.props[p]!.setAt(_local(l), v, tolerance: halfFrame);
    notifyListeners();
  }

  void toggleKey(Prop p) {
    final l = selected;
    if (l == null || l.locked) return;
    final ap = l.props[p]!;
    final t = _local(l);
    final state = keyState(p);
    edit(
      state == KeyState.onKey ? 'удаление keyframe' : 'добавление keyframe',
      () {
        if (state == KeyState.onKey) {
          ap.removeKeyAt(t, tolerance: halfFrame);
        } else {
          ap.insertKey(Keyframe(t, ap.valueAt(t)));
        }
      },
    );
  }

  /// Keyframe whose outgoing segment contains the playhead (or the key on it).
  ///
  /// Before the first key the first segment is used; on or after the last key
  /// (which has no outgoing segment) the last segment is used.
  Keyframe? segmentKey(Layer l, Prop p) {
    final ap = l.props[p]!;
    if (ap.keys.length < 2) return null;
    final t = _local(l) + halfFrame;
    var found = ap.keys.first;
    for (final k in ap.keys) {
      if (k.t <= t) found = k;
    }
    if (identical(found, ap.keys.last)) found = ap.keys[ap.keys.length - 2];
    return found;
  }

  void setInterp(Prop p, Interp interp) {
    final l = selected;
    if (l == null) return;
    final k = segmentKey(l, p);
    if (k == null) return;
    edit('интерполяция', () => k.interp = interp);
  }

  void jumpKey(int dir) {
    final l = selected;
    if (l == null) return;
    final times = l.keyTimes.map((t) => t + l.start).toList();
    if (dir > 0) {
      for (final t in times) {
        if (t > playhead + halfFrame) return seek(t);
      }
    } else {
      for (final t in times.reversed) {
        if (t < playhead - halfFrame) return seek(t);
      }
    }
  }

  // ---------------------------------------------------------------- layers

  int _defaultDuration() => 3 * usPerSecond;

  Map<Prop, AnimProp> _centerProps() =>
      Layer.defaultProps(x: project.width / 2, y: project.height / 2);

  double get _unit => project.width / 1080;

  void _insertTop(Layer l, String label, EditorPanel open) {
    edit(label, () {
      project.layers.insert(0, l);
      selectedId = l.id;
      panel = open;
    });
  }

  void addText() {
    final n = project.layers.where((l) => l.type == LayerType.text).length + 1;
    _insertTop(
      Layer(
        name: 'Текст $n',
        type: LayerType.text,
        start: playhead,
        duration: _defaultDuration(),
        props: _centerProps(),
        text: 'Текст',
        fontSize: 140 * _unit,
        color: const Color(0xFFF2F5F5),
      ),
      'добавление текста',
      EditorPanel.text,
    );
  }

  void addShape(ShapeKind kind) {
    final n = project.layers.where((l) => l.type == LayerType.shape).length + 1;
    _insertTop(
      Layer(
        name: 'Фигура $n',
        type: LayerType.shape,
        start: playhead,
        duration: _defaultDuration(),
        props: _centerProps(),
        shape: kind,
        width: 520 * _unit,
        height: 520 * _unit,
      ),
      'добавление фигуры',
      EditorPanel.shape,
    );
  }

  void addMedia(LayerType type) {
    final isVideo = type == LayerType.video;
    final n = project.layers.where((l) => l.type == type).length + 1;
    _insertTop(
      Layer(
        name: isVideo ? 'Видео $n' : 'Фото $n',
        type: type,
        start: playhead,
        duration: isVideo ? 5 * usPerSecond : _defaultDuration(),
        props: _centerProps(),
        width: project.width.toDouble(),
        height: project.height.toDouble(),
        color: isVideo ? const Color(0xFF1A2F4A) : const Color(0xFF3A2F5E),
        color2: isVideo ? const Color(0xFF55C7B5) : const Color(0xFF8E7CFF),
      ),
      isVideo ? 'добавление видео' : 'добавление фото',
      EditorPanel.none,
    );
  }

  void addAudio() {
    final n = project.layers.where((l) => l.type == LayerType.audio).length + 1;
    edit('добавление аудио', () {
      final l = Layer(
        name: 'Аудио $n',
        type: LayerType.audio,
        start: 0,
        duration: project.duration,
      );
      project.layers.add(l); // audio goes to the bottom
      selectedId = l.id;
      panel = EditorPanel.none;
    });
  }

  void deleteSelected() {
    final l = selected;
    if (l == null) return;
    edit('удаление слоя', () {
      project.layers.remove(l);
      selectedId = null;
      panel = EditorPanel.none;
    });
  }

  void duplicateSelected() {
    final l = selected;
    if (l == null) return;
    edit('дублирование', () {
      final c = l.copy(newIdentity: true)..name = '${l.name} копия';
      project.layers.insert(project.layers.indexOf(l), c);
      selectedId = c.id;
    });
  }

  bool get canSplit {
    final l = selected;
    return l != null &&
        !l.locked &&
        playhead > l.start + project.frameUs &&
        playhead < l.end - project.frameUs;
  }

  void splitSelected() {
    final l = selected;
    if (l == null || !canSplit) return;
    edit('разрезание', () {
      final cut = playhead - l.start;
      final right = l.copy(newIdentity: true)
        ..start = playhead
        ..duration = l.end - playhead;
      for (final p in right.props.values) {
        for (final k in p.keys) {
          k.t -= cut;
        }
      }
      l.duration = cut;
      project.layers.insert(project.layers.indexOf(l), right);
      selectedId = right.id;
    });
  }

  void toggleVisible(Layer l) => edit(
    l.visible ? 'скрытие слоя' : 'показ слоя',
    () => l.visible = !l.visible,
  );

  void toggleLocked(Layer l) => edit(
    l.locked ? 'разблокировка слоя' : 'блокировка слоя',
    () => l.locked = !l.locked,
  );

  /// Live move during a drag (call [beginEdit] first).
  void moveLive(Layer l, int newStart) {
    l.start = newStart.clamp(0, 1 << 40);
    notifyListeners();
  }

  /// Live trim of the in-point; animation stays anchored in project time.
  void trimStartLive(Layer l, int newStart) {
    final minDur = project.frameUs * 2;
    newStart = newStart.clamp(0, l.end - minDur);
    final delta = newStart - l.start;
    for (final p in l.props.values) {
      for (final k in p.keys) {
        k.t -= delta;
      }
    }
    l.duration -= delta;
    l.start = newStart;
    notifyListeners();
  }

  void trimEndLive(Layer l, int newEnd) {
    final minDur = project.frameUs * 2;
    l.duration = (newEnd - l.start).clamp(minDur, 1 << 40);
    notifyListeners();
  }

  void reorder(Layer l, int newIndex) {
    final from = project.layers.indexOf(l);
    newIndex = newIndex.clamp(0, project.layers.length - 1);
    if (from == newIndex) return;
    edit('порядок слоёв', () {
      project.layers.removeAt(from);
      project.layers.insert(newIndex, l);
    });
  }

  /// Times a dragged edge can snap to: playhead and other layers' edges.
  List<int> snapTargets({String? exceptId}) => [
    playhead,
    0,
    for (final l in project.layers)
      if (l.id != exceptId) ...[l.start, l.end],
  ];
}

class _Snapshot {
  final Project project;
  final String? selectedId;
  final String label;
  _Snapshot(this.project, this.selectedId, this.label);
}

// ------------------------------------------------------------------ demo

Project demoProject() {
  const s = usPerSecond;
  final bg = Layer(
    name: 'Поток.mp4',
    type: LayerType.video,
    start: 0,
    duration: 10 * s,
    width: 1080,
    height: 1920,
    color: const Color(0xFF123A44),
    color2: const Color(0xFF24DCC5),
  );
  bg.props[Prop.scale] = AnimProp(1, [
    Keyframe(0, 1.0, interp: Interp.easeInOut),
    Keyframe(10 * s, 1.15),
  ]);

  final ring = Layer(
    name: 'Круг',
    type: LayerType.shape,
    shape: ShapeKind.ellipse,
    start: 1 * s,
    duration: 7 * s,
    width: 420,
    height: 420,
    color: const Color(0xFF55C7B5),
    color2: const Color(0xFF24DCC5),
  );
  ring.props[Prop.posY] = AnimProp(960, [
    Keyframe(0, 2300, interp: Interp.easeOut),
    Keyframe((1.2 * s).round(), 760),
  ]);
  ring.props[Prop.rotation] = AnimProp(0, [
    Keyframe(0, -90, interp: Interp.easeInOut),
    Keyframe(4 * s, 90),
  ]);
  ring.props[Prop.opacity] = AnimProp(0.85);

  final title = Layer(
    name: 'Заголовок',
    type: LayerType.text,
    text: 'EVOLION',
    fontSize: 170,
    start: (1.5 * s).round(),
    duration: (6.5 * s).round(),
    color: const Color(0xFFF2F5F5),
  );
  title.props[Prop.posY] = AnimProp(1250);
  title.props[Prop.scale] = AnimProp(1, [
    Keyframe(
      0,
      0.2,
      interp: Interp.custom,
      curve: const CubicBezier(0.2, 1.6, 0.4, 1),
    ),
    Keyframe((0.9 * s).round(), 1.0),
  ]);
  title.props[Prop.opacity] = AnimProp(1, [
    Keyframe(0, 0, interp: Interp.linear),
    Keyframe((0.5 * s).round(), 1),
  ]);

  final sub = Layer(
    name: 'Подзаголовок',
    type: LayerType.text,
    text: 'EVOLUTION OF MOTION',
    fontSize: 60,
    start: (2.5 * s).round(),
    duration: (5.5 * s).round(),
    color: const Color(0xFF55C7B5),
  );
  sub.props[Prop.posY] = AnimProp(1400, [
    Keyframe(0, 1500, interp: Interp.easeOut),
    Keyframe((0.8 * s).round(), 1400),
  ]);
  sub.props[Prop.opacity] = AnimProp(1, [
    Keyframe(0, 0, interp: Interp.easeOut),
    Keyframe((0.8 * s).round(), 1),
  ]);

  final music = Layer(
    name: 'Музыка.mp3',
    type: LayerType.audio,
    start: 0,
    duration: 10 * s,
  );

  return Project(name: 'Трейлер', layers: [sub, title, ring, bg, music]);
}
