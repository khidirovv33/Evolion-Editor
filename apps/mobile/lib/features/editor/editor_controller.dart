import 'dart:async';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/log.dart';
import '../../l10n/app_localizations.dart';
import 'editor_model.dart';

/// Bottom sheet shown over the timeline (SCREENS.md §2.6).
enum EditorPanel { none, add, properties, animation, curve }

/// Ease presets of the Animation panel (PROJECT_MODEL §5).
abstract final class EasePresets {
  static const easeIn = [0.42, 0.0, 1.0, 1.0];
  static const easeOut = [0.0, 0.0, 0.58, 1.0];
  static const easeInOut = [0.42, 0.0, 0.58, 1.0];
  static const curveDefault = [0.25, 0.1, 0.25, 1.0];
}

/// Editor state: the engine document (re-read on every project change),
/// selection, playhead, timeline zoom and the open panel. All project edits go
/// through engine operations; nothing here mutates the document.
class EditorController extends ChangeNotifier {
  EditorController({
    required this.project,
    required Stream<EngineEvent> events,
    required this.onMessage,
  }) {
    _read();
    _sub = events
        .where((e) => e.type == EngineEventType.projectChanged)
        .listen((_) => refresh());
  }

  final EvoProject project;

  /// Shows a short message (toast) to the user.
  final void Function(String message) onMessage;

  /// Localized strings for transaction labels; set by the screen.
  late L10n l10n;

  late StreamSubscription<EngineEvent> _sub;
  late Map<String, dynamic> doc;
  late Map<String, dynamic> comp;
  late List<LayerRow> rows;
  int _docVersion = 0;

  int _playhead = 0;
  double _playPos = 0;
  bool _playing = false;
  double pxPerSecond = 90;
  bool snapping = true;
  String? _selectedId;
  EditorPanel _panel = EditorPanel.none;

  /// Property chosen in the Animation panel (dotted path).
  String? animProp;

  String? _gesture;

  // ------------------------------------------------------------------ state

  int get playhead => _playhead;
  bool get playing => _playing;
  String? get selectedId => _selectedId;
  EditorPanel get panel => _panel;
  bool get gestureActive => _gesture != null;

  int get width => comp['width'] as int;
  int get height => comp['height'] as int;
  int get duration => comp['duration'] as int;
  FrameRate get frameRate =>
      FrameRate.fromJson(comp['frameRate'] as Map<String, dynamic>);
  int get frameTicks => frameRate.frameTicks;
  int get halfFrame => frameTicks ~/ 2;

  LayerRow? rowOf(String? id) {
    if (id == null) return null;
    for (final r in rows) {
      if (r.id == id) return r;
    }
    return null;
  }

  LayerRow? get selected => rowOf(_selectedId);

  void _read() {
    doc = project.document();
    final mainId = doc['mainCompositionId'];
    comp = (doc['compositions'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['id'] == mainId);
    rows = flattenLayers(comp['layers'] as List);
    _docVersion++;
    _evalCache = null;
  }

  /// Re-reads the document after an engine change.
  void refresh() {
    _read();
    if (_selectedId != null && rowOf(_selectedId) == null) {
      _selectedId = null;
      if (_panel != EditorPanel.add) _panel = EditorPanel.none;
    }
    notifyListeners();
  }

  // -------------------------------------------------------------- evaluate

  (int, int, Map<String, EvaluatedLayer>)? _evalCache;

  /// Values of every layer at the playhead (engine `evaluate`).
  Map<String, EvaluatedLayer> get evaluated {
    final c = _evalCache;
    if (c != null && c.$1 == _docVersion && c.$2 == _playhead) return c.$3;
    Map<String, EvaluatedLayer> v;
    try {
      v = project.evaluate(_playhead);
    } on EngineException catch (e) {
      Log.warning('editor', 'evaluate failed: ${e.status.name}');
      v = const {};
    }
    _evalCache = (_docVersion, _playhead, v);
    return v;
  }

  /// Layer-local time of [id] at the playhead.
  int localTime(String id) {
    final ev = evaluated[id];
    if (ev != null) return ev.local;
    final r = rowOf(id);
    return r == null ? _playhead : _playhead - r.origin;
  }

  // ------------------------------------------------------------- selection

  void select(String? id) {
    if (_selectedId == id) return;
    // A drag whose widget goes away gets no end callback: close it here.
    endEdit();
    _selectedId = id;
    if (id == null &&
        (_panel == EditorPanel.properties ||
            _panel == EditorPanel.animation ||
            _panel == EditorPanel.curve)) {
      _panel = EditorPanel.none;
    }
    animProp = null;
    notifyListeners();
  }

  void setAnimProp(String prop) {
    animProp = prop;
    notifyListeners();
  }

  void openPanel(EditorPanel p) {
    if (_panel == p) return;
    endEdit();
    _panel = p;
    notifyListeners();
  }

  // -------------------------------------------------------- time, playback

  int _quantize(int t) => (t / frameTicks).round() * frameTicks;

  void seek(int t) {
    final q = _quantize(t.clamp(0, duration));
    _playPos = q.toDouble();
    if (q == _playhead) return;
    _playhead = q;
    notifyListeners();
  }

  void stepFrames(int n) => seek(_playhead + n * frameTicks);

  void setPlaying(bool v) {
    if (_playing == v) return;
    _playing = v;
    _playPos = _playhead.toDouble();
    if (v && _playhead >= duration - frameTicks) {
      _playhead = 0;
      _playPos = 0;
    }
    notifyListeners();
  }

  /// Advances playback by wall-clock [dt] (called from the screen's Ticker).
  void advance(Duration dt) {
    if (!_playing) return;
    _playPos += dt.inMicroseconds * ticksPerSecond / 1e6;
    if (_playPos >= duration) _playPos = 0; // loop
    final t = (_playPos / frameTicks).floor() * frameTicks;
    if (t != _playhead) {
      _playhead = t;
      notifyListeners();
    }
  }

  void zoom(double factor) {
    pxPerSecond = (pxPerSecond * factor).clamp(12.0, 900.0);
    notifyListeners();
  }

  void setZoom(double pps) {
    pxPerSecond = pps.clamp(12.0, 900.0);
    notifyListeners();
  }

  void toggleSnapping() {
    snapping = !snapping;
    notifyListeners();
  }

  /// Snap points for timeline drags: playhead, 0, end and other layers' edges.
  List<int> snapTargets({String? exceptId}) => [
    _playhead,
    0,
    duration,
    for (final r in rows)
      if (r.id != exceptId) ...[r.start, r.end],
  ];

  /// Moves the playhead to the previous / next keyframe of the selected layer.
  void jumpKey(int dir) {
    final r = selected;
    if (r == null) return;
    final times = r.keyTimes;
    if (dir < 0) {
      final prev = times.where((t) => t < _playhead - halfFrame);
      if (prev.isNotEmpty) seek(prev.last);
    } else {
      final next = times.where((t) => t > _playhead + halfFrame);
      if (next.isNotEmpty) seek(next.first);
    }
  }

  // ------------------------------------------------------------ operations

  bool _guard(void Function() action) {
    try {
      action();
      return true;
    } on EngineException catch (e) {
      Log.warning('editor', 'operation rejected: ${e.status.name}');
      onMessage(e.message);
      return false;
    } on TypeError catch (e) {
      // Malformed op data (e.g. from AI) must not crash the editor.
      Log.warning('editor', 'malformed operation: $e');
      onMessage(e.toString());
      return false;
    }
  }

  /// One transaction = one undo step.
  bool apply(String label, List<Map<String, dynamic>> ops) {
    endEdit();
    return _guard(() => project.apply(Tx(label, ops)));
  }

  /// Starts a gesture (one undo step for all [editLive] calls until [endEdit]).
  void beginEdit(String label) {
    if (_gesture != null) return;
    if (_playing) setPlaying(false);
    if (_guard(() => project.beginGesture(label))) _gesture = label;
  }

  void editLive(Map<String, dynamic> op) {
    if (_gesture == null) return;
    _guard(() => project.gestureApply(op));
  }

  void endEdit({bool commit = true}) {
    if (_gesture == null) return;
    _gesture = null;
    _guard(() => project.endGesture(commit: commit));
    notifyListeners();
  }

  String undo() {
    String label = '';
    _guard(() => label = project.undo());
    return label;
  }

  String redo() {
    String label = '';
    _guard(() => label = project.redo());
    return label;
  }

  // ------------------------------------------------------ write rule (S2)

  /// Operation that writes [value] to [prop] of [layerId] at the playhead:
  /// a property with keys records a key at the layer-local playhead time
  /// (reusing the key there, else a new one); a static property changes its
  /// value (USER_FLOWS S2).
  Map<String, dynamic> writeOp(String layerId, String prop, Object value) {
    final row = rowOf(layerId)!;
    final keys = keysOf(propAt(row.layer, prop));
    if (keys.isEmpty) {
      return {
        'op': 'prop.set',
        'layerId': layerId,
        'prop': prop,
        'value': value,
      };
    }
    final local = localTime(layerId);
    final k = keyNear(keys, local, halfFrame);
    if (k != null) return _keyOp(layerId, prop, k, v: value);
    return {
      'op': 'key.set',
      'layerId': layerId,
      'prop': prop,
      'keyId': newUlid(),
      't': local,
      'v': value,
      'interp': 'linear',
    };
  }

  /// `key.set` that rewrites [k] keeping its id, time and easing unless given.
  Map<String, dynamic> _keyOp(
    String layerId,
    String prop,
    Map<String, dynamic> k, {
    Object? v,
    String? interp,
    List<double>? ease,
  }) {
    final i = interp ?? k['interp'] as String? ?? 'linear';
    final e = i == 'bezier' ? (ease ?? k['ease']) : null;
    return {
      'op': 'key.set',
      'layerId': layerId,
      'prop': prop,
      'keyId': k['id'],
      't': k['t'],
      'v': v ?? k['v'],
      'interp': i,
      'ease': ?e,
    };
  }

  /// ◆ state of [prop] at the playhead.
  EvoKeyState keyStateOf(String layerId, String prop) {
    final row = rowOf(layerId);
    if (row == null) return EvoKeyState.none;
    final keys = keysOf(propAt(row.layer, prop));
    if (keys.isEmpty) return EvoKeyState.none;
    return keyNear(keys, localTime(layerId), halfFrame) != null
        ? EvoKeyState.onKey
        : EvoKeyState.animated;
  }

  /// ◆ tap: adds a key with the current value, or removes the key here.
  void toggleKey(String layerId, String prop, Object currentValue) {
    final row = rowOf(layerId);
    if (row == null) return;
    if (row.locked) return onMessage(l10n.layerLocked);
    final keys = keysOf(propAt(row.layer, prop));
    final local = localTime(layerId);
    final k = keyNear(keys, local, halfFrame);
    if (k != null) {
      apply(l10n.removeKeyLabel, [
        {'op': 'key.remove', 'layerId': layerId, 'prop': prop, 't': k['t']},
      ]);
    } else {
      apply(l10n.addKeyLabel, [
        {
          'op': 'key.set',
          'layerId': layerId,
          'prop': prop,
          'keyId': newUlid(),
          't': local,
          'v': currentValue,
          'interp': 'linear',
        },
      ]);
    }
  }

  /// Key that starts the segment under the playhead for [prop] of [layerId].
  Map<String, dynamic>? segmentKey(String layerId, String prop) {
    final row = rowOf(layerId);
    if (row == null) return null;
    final keys = keysOf(propAt(row.layer, prop));
    final i = segmentIndex(keys, localTime(layerId), halfFrame);
    return i == null ? null : keys[i];
  }

  /// Number of keys of [prop].
  int keyCount(String layerId, String prop) {
    final row = rowOf(layerId);
    return row == null ? 0 : keysOf(propAt(row.layer, prop)).length;
  }

  /// Sets the interpolation of the segment key (Animation panel chips).
  void setInterp(
    String layerId,
    String prop,
    String interp, [
    List<double>? ease,
  ]) {
    final k = segmentKey(layerId, prop);
    if (k == null) return;
    apply(l10n.interpLabel, [
      _keyOp(layerId, prop, k, interp: interp, ease: ease),
    ]);
  }

  /// Live ease change inside a curve-editor gesture.
  void setEaseLive(
    String layerId,
    String prop,
    String keyId,
    List<double> ease,
  ) {
    final row = rowOf(layerId);
    if (row == null) return;
    final k = keysOf(propAt(row.layer, prop)).where((k) => k['id'] == keyId);
    if (k.isEmpty) return;
    editLive(_keyOp(layerId, prop, k.first, interp: 'bezier', ease: ease));
  }

  // ---------------------------------------------------------- layer edits

  int _countKind(String kind) => rows.where((r) => r.kind == kind).length + 1;

  Map<String, dynamic> _baseLayer(String kind, String name) => {
    'id': newUlid(),
    'kind': kind,
    'name': name,
    'visible': true,
    'locked': false,
    'time': {'offset': _playhead, 'in': 0, 'out': 3 * ticksPerSecond},
    'transform': {
      'anchor': {
        'value': [0, 0],
      },
      'position': {
        'value': [width / 2, height / 2],
      },
      'scale': {
        'value': [1, 1],
      },
      'rotation': {'value': 0},
      'opacity': {'value': 1},
    },
  };

  bool _addLayer(String label, Map<String, dynamic> layer) {
    final ok = apply(label, [
      {
        'op': 'layer.add',
        'compositionId': comp['id'],
        'index': 0,
        'layer': layer,
      },
    ]);
    if (ok) {
      _selectedId = layer['id'] as String;
      _panel = EditorPanel.none;
      notifyListeners();
    }
    return ok;
  }

  bool addText() {
    final layer = _baseLayer('text', l10n.textLayerName(_countKind('text')));
    layer['text'] = {
      'content': {'value': 'EVOLION'},
      'font': {'family': 'Inter', 'weight': 700, 'italic': false},
      'size': {'value': 140 * width / 1080},
      'color': {
        'value': [0.949, 0.961, 0.961, 1],
      },
      'align': 'center',
    };
    return _addLayer(l10n.addTextLabel, layer);
  }

  bool addShape(String type) {
    final layer = _baseLayer('shape', l10n.shapeLayerName(_countKind('shape')));
    final side = (width < height ? width : height) * 0.4;
    final geometry = switch (type) {
      'star' => {
        'type': 'star',
        'points': 5,
        'outerRadius': {'value': side / 2},
        'innerRadius': {'value': side / 4.5},
      },
      'ellipse' => {
        'type': 'ellipse',
        'size': {
          'value': [side, side],
        },
      },
      _ => {
        'type': 'rect',
        'size': {
          'value': [side, side],
        },
        'radius': {'value': side * 0.08},
      },
    };
    layer['shape'] = {
      'geometry': geometry,
      'fill': {
        'type': 'solid',
        'color': {
          'value': [0.333, 0.78, 0.71, 1],
        },
      },
    };
    return _addLayer(l10n.addShapeLabel, layer);
  }

  bool addSolid() {
    final layer = _baseLayer('solid', l10n.solidLayerName(_countKind('solid')));
    layer['color'] = {
      'value': [0.455, 0.4, 0.82, 1],
    };
    layer['width'] = width;
    layer['height'] = height;
    return _addLayer(l10n.addSolidLabel, layer);
  }

  void deleteSelected() {
    final id = _selectedId;
    if (id == null) return;
    apply(l10n.deleteLayerLabel, [
      {'op': 'layer.remove', 'layerId': id},
    ]);
  }

  void duplicateSelected() {
    final r = selected;
    if (r == null) return;
    final ids = newIdsFor(r.layer);
    if (apply(l10n.duplicateLayerLabel, [
      {'op': 'layer.duplicate', 'layerId': r.id, 'newIds': ids},
    ])) {
      select(ids[r.id]);
    }
  }

  void splitSelected() {
    final r = selected;
    if (r == null) return;
    if (r.locked) return onMessage(l10n.layerLocked);
    final at = _playhead - r.origin;
    if (at <= r.inPoint || at >= r.outPoint) {
      return onMessage(l10n.splitOutside);
    }
    apply(l10n.splitLayerLabel, [
      {
        'op': 'layer.split',
        'layerId': r.id,
        'at': at,
        'newIds': newIdsFor(r.layer),
      },
    ]);
  }

  void rename(String id, String name) {
    final r = rowOf(id);
    final n = name.trim();
    if (r == null || n.isEmpty || n == r.name) return;
    apply(l10n.renameLayerLabel, [
      {
        'op': 'layer.update',
        'layerId': id,
        'set': {'name': n},
      },
    ]);
  }

  void setVisible(String id, bool visible) => apply(l10n.visibilityLabel, [
    {
      'op': 'layer.update',
      'layerId': id,
      'set': {'visible': visible},
    },
  ]);

  void setLocked(String id, bool locked) => apply(l10n.lockLabel, [
    {
      'op': 'layer.update',
      'layerId': id,
      'set': {'locked': locked},
    },
  ]);

  @override
  void dispose() {
    _sub.cancel();
    if (_gesture != null) {
      _gesture = null;
      try {
        project.endGesture(commit: false);
      } on EngineException catch (_) {}
    }
    super.dispose();
  }
}
