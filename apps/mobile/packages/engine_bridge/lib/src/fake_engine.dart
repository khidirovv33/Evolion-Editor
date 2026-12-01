// In-memory engine with the same operation semantics as the C++ engine
// (engine/project/src/ops.cpp). Used by UI development and widget tests so
// screens run without a native build. Not persisted.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'api.dart';
import 'fake_evaluator.dart';

class FakeEngine implements EvoEngine {
  final _projects = <String, _FakeProject>{};
  final _events = StreamController<EngineEvent>.broadcast(sync: true);
  final _rng = Random(7);
  int _seq = 0;

  @override
  Stream<EngineEvent> get events => _events.stream;

  void _emit(EngineEventType type, Map<String, dynamic> data) =>
      _events.add(EngineEvent(type, data));

  String _id() {
    const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    final n = _seq++;
    final tail = List.generate(10, (_) => alphabet[_rng.nextInt(32)]).join();
    return '01JF${n.toRadixString(32).toUpperCase().padLeft(12, '0').replaceAll(RegExp('[ILOU]'), 'Z')}$tail';
  }

  @override
  List<ProjectSummary> listProjects() => [
    for (final p in _projects.values)
      ProjectSummary.fromJson({
        'path': p.path,
        'id': p.doc['id'],
        'name': p.doc['meta']['name'],
        'modifiedAt': p.doc['meta']['modifiedAt'],
        ...() {
          final c =
              (p.doc['compositions'] as List).first as Map<String, dynamic>;
          return {
            'width': c['width'],
            'height': c['height'],
            'frameRate': c['frameRate'],
            'duration': c['duration'],
          };
        }(),
      }),
  ];

  @override
  EvoProject createProject(ProjectSettings s) {
    if (s.width < 16 || s.height < 16 || s.width > 8192 || s.height > 8192) {
      throw EngineException(
        EvoStatus.invalidOperation,
        'width/height out of range',
      );
    }
    final id = _id(), compId = _id();
    final now = DateTime.now().toUtc().toIso8601String();
    final doc = <String, dynamic>{
      'format': 'evolion.project',
      'schemaVersion': 1,
      'id': id,
      'meta': {
        'name': s.name,
        'createdAt': now,
        'modifiedAt': now,
        'appVersion': '0.1.0-fake',
        'revision': 0,
      },
      'settings': {
        'colorSpace': 'srgb',
        'audioSampleRate': 48000,
        'previewQuality': 'auto',
        'compositing': s.compositing,
      },
      'assets': <dynamic>[],
      'compositions': [
        {
          'id': compId,
          'name': 'Основная',
          'width': s.width,
          'height': s.height,
          'frameRate': s.frameRate.toJson(),
          'duration': s.duration,
          'background': [0, 0, 0, 1],
          'layers': <dynamic>[],
          'markers': <dynamic>[],
        },
      ],
      'mainCompositionId': compId,
    };
    final p = _FakeProject(this, 'fake://$id.evproj', doc);
    _projects[p.path] = p;
    return p;
  }

  @override
  EvoProject openProject(String path) {
    final p = _projects[path];
    if (p == null) {
      throw EngineException(EvoStatus.notFound, 'no project package at $path');
    }
    return p;
  }

  @override
  void dispose() => _events.close();

  @override
  void registerFont(String family, int weight, bool italic, Uint8List bytes) {}
}

class _Step {
  _Step(this.label, this.tx, this.inverse);
  final String label;
  final List<Map<String, dynamic>> tx;
  List<Map<String, dynamic>> inverse;
}

class _FakeProject implements EvoProject {
  _FakeProject(this._engine, this.path, this.doc);

  final FakeEngine _engine;
  final String path;
  Map<String, dynamic> doc;
  int _revision = 0;
  final _undo = <_Step>[], _redo = <_Step>[];
  String? _gestureLabel;
  final _gestureOps = <Map<String, dynamic>>[],
      _gestureInverses = <Map<String, dynamic>>[];

  static Map<String, dynamic> _copy(Map<String, dynamic> m) =>
      jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

  @override
  Map<String, dynamic> document() => _copy(doc);

  @override
  Map<String, dynamic> object(String id) {
    final hit = _find(doc, id);
    if (hit == null) {
      throw EngineException(EvoStatus.notFound, 'no object with id $id');
    }
    return _copy(hit);
  }

  static Map<String, dynamic>? _find(Object? node, String id) {
    if (node is Map<String, dynamic>) {
      if (node['id'] == id) return node;
      for (final e in node.entries) {
        if (e.key == 'keys') continue;
        final hit = _find(e.value, id);
        if (hit != null) return hit;
      }
    } else if (node is List) {
      for (final v in node) {
        final hit = _find(v, id);
        if (hit != null) return hit;
      }
    }
    return null;
  }

  @override
  int get revision => _revision;

  @override
  Map<String, EvaluatedLayer> evaluate(int t) => evaluateDocument(doc, t);

  @override
  Uint8List? renderFrame(int t, int width, int height) => null;

  @override
  Future<PreviewSurface?> createPreview(int width, int height) async => null;

  void _changed(String label) => _engine._emit(EngineEventType.projectChanged, {
    'revision': _revision,
    'label': label,
  });

  List<Map<String, dynamic>> _applyAll(List<Map<String, dynamic>> ops) {
    final inverses = <Map<String, dynamic>>[];
    try {
      for (final op in ops) {
        inverses.add(_Ops(doc).apply(op));
      }
    } catch (_) {
      for (final inv in inverses.reversed) {
        _Ops(doc).apply(inv);
      }
      rethrow;
    }
    return inverses.reversed.toList();
  }

  @override
  Map<String, dynamic> apply(Tx tx) {
    if (_gestureLabel != null) {
      throw EngineException(
        EvoStatus.invalidOperation,
        'a gesture is in progress',
      );
    }
    final inverse = _applyAll(tx.ops);
    _revision++;
    _undo.add(_Step(tx.label, tx.ops, inverse));
    _redo.clear();
    _changed(tx.label);
    return {'label': tx.label, 'ops': inverse};
  }

  @override
  void beginGesture(String label) {
    if (_gestureLabel != null) {
      throw EngineException(EvoStatus.busy, 'a gesture is already in progress');
    }
    _gestureLabel = label;
    _gestureOps.clear();
    _gestureInverses.clear();
  }

  @override
  void gestureApply(Map<String, dynamic> op) {
    if (_gestureLabel == null) {
      throw EngineException(
        EvoStatus.invalidOperation,
        'no gesture in progress',
      );
    }
    _gestureInverses.add(_Ops(doc).apply(op));
    _gestureOps.add(op);
    _engine._emit(EngineEventType.projectChanged, {
      'revision': _revision,
      'live': true,
    });
  }

  @override
  void endGesture({required bool commit}) {
    final label = _gestureLabel;
    if (label == null) {
      throw EngineException(
        EvoStatus.invalidOperation,
        'no gesture in progress',
      );
    }
    _gestureLabel = null;
    if (_gestureOps.isEmpty) return;
    final inverse = _gestureInverses.reversed.toList();
    if (!commit) {
      for (final op in inverse) {
        _Ops(doc).apply(op);
      }
    } else {
      _revision++;
      _undo.add(_Step(label, List.of(_gestureOps), inverse));
      _redo.clear();
    }
    _changed(commit ? 'gesture' : 'gesture cancelled');
  }

  @override
  bool get canUndo => _undo.isNotEmpty && _gestureLabel == null;
  @override
  bool get canRedo => _redo.isNotEmpty && _gestureLabel == null;

  @override
  String undo() {
    if (!canUndo) {
      throw EngineException(EvoStatus.invalidOperation, 'nothing to undo');
    }
    _applyAll(_undo.last.inverse);
    final step = _undo.removeLast();
    _revision++;
    _redo.add(step);
    _changed('undo: ${step.label}');
    return step.label;
  }

  @override
  String redo() {
    if (!canRedo) {
      throw EngineException(EvoStatus.invalidOperation, 'nothing to redo');
    }
    final inverse = _applyAll(_redo.last.tx);
    final step = _redo.removeLast()..inverse = inverse;
    _revision++;
    _undo.add(step);
    _changed('redo: ${step.label}');
    return step.label;
  }

  @override
  void save() => doc['meta']['revision'] = _revision;

  @override
  void close() {
    if (_gestureLabel != null) endGesture(commit: false);
    save();
  }
}

/// Dart port of engine/project/src/ops.cpp (same names, checks and inverses).
class _Ops {
  _Ops(this.doc);

  /// Maximum depth of nested groups (PROJECT_MODEL §4.1), as in ops.cpp.
  static const _maxGroupNesting = 32;

  static int _subtreeDepth(Object? layer, int limit) {
    if (layer is! Map || layer['kind'] != 'group') return 0;
    if (limit < 0) return 1;
    var deepest = 0;
    final children = layer['layers'];
    if (children is List) {
      for (final c in children) {
        deepest = max(deepest, _subtreeDepth(c, limit - 1));
      }
    }
    return 1 + deepest;
  }

  static int _groupLevel(Object? layers, String groupId, int level) {
    if (layers is! List || level > _maxGroupNesting) return 0;
    for (final l in layers) {
      if (l is! Map) continue;
      if (l['id'] == groupId) return level + 1;
      final found = _groupLevel(l['layers'], groupId, level + 1);
      if (found != 0) return found;
    }
    return 0;
  }

  final Map<String, dynamic> doc;

  Never _fail(String m) => throw EngineException(EvoStatus.invalidOperation, m);

  ({List<dynamic> container, int index}) _findLayer(String id) {
    ({List<dynamic> container, int index})? search(List<dynamic> layers) {
      for (var i = 0; i < layers.length; i++) {
        final l = layers[i] as Map<String, dynamic>;
        if (l['id'] == id) return (container: layers, index: i);
        if (l['layers'] is List) {
          final hit = search(l['layers'] as List<dynamic>);
          if (hit != null) return hit;
        }
      }
      return null;
    }

    for (final c in doc['compositions'] as List) {
      final hit = search(
        (c as Map<String, dynamic>)['layers'] as List<dynamic>,
      );
      if (hit != null) return hit;
    }
    _fail('layer not found: $id');
  }

  Map<String, dynamic> _layer(String id) {
    final r = _findLayer(id);
    return r.container[r.index] as Map<String, dynamic>;
  }

  bool _exists(String id) {
    try {
      _findLayer(id);
      return true;
    } on EngineException {
      return false;
    }
  }

  /// Parent map and key of a dotted property path inside a layer.
  (Map<String, dynamic>, String) _prop(
    Map<String, dynamic> layer,
    String path,
  ) {
    final parts = path.split('.');
    var cur = layer;
    for (var i = 0; i < parts.length - 1; i++) {
      final next = cur[parts[i]];
      if (next is! Map<String, dynamic>) _fail('property not found: $path');
      cur = next;
    }
    if (!cur.containsKey(parts.last)) _fail('property not found: $path');
    return (cur, parts.last);
  }

  static bool _sameShape(Object? a, Object? b) {
    if (a is num && b is num) return true;
    if (a is String && b is String) return true;
    if (a is List && b is List) return a.length == b.length;
    if (a is Map && b is Map) return true;
    return false;
  }

  static Object? _sample(Map<String, dynamic> prop) => prop.containsKey('value')
      ? prop['value']
      : ((prop['keys'] as List).first as Map)['v'];

  static dynamic _clone(Object? v) =>
      v == null ? null : jsonDecode(jsonEncode(v));

  // ---- Helpers for the step-06 operations (PROJECT_MODEL.md §9.1) --------

  Object? _field(Map<String, dynamic> op, String key) {
    if (!op.containsKey(key)) _fail('missing field $key');
    return op[key];
  }

  String _stringField(Map<String, dynamic> op, String key) {
    final v = op[key];
    if (!op.containsKey(key)) _fail('missing field $key');
    if (v is! String) _fail('$key must be a string');
    return v;
  }

  int _intField(Map<String, dynamic> op, String key) {
    final v = op[key];
    if (!op.containsKey(key)) _fail('missing field $key');
    if (v is! int) _fail('$key must be an integer');
    return v;
  }

  static const _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// ULID shape from the schema: ^[0-7][0-9A-HJKMNP-TV-Z]{25}$.
  static bool _isUlid(String s) {
    if (s.length != 26 || s.codeUnitAt(0) < 0x30 || s.codeUnitAt(0) > 0x37) {
      return false;
    }
    for (var i = 0; i < s.length; i++) {
      if (!_crockford.contains(s[i])) return false;
    }
    return true;
  }

  /// Every string stored under an "id" key inside [j], at any depth.
  static void _collectIds(Object? j, List<String> out) {
    if (j is Map) {
      for (final e in j.entries) {
        if (e.key == 'id' && e.value is String) {
          out.add(e.value as String);
        } else {
          _collectIds(e.value, out);
        }
      }
    } else if (j is List) {
      for (final e in j) {
        _collectIds(e, out);
      }
    }
  }

  /// Replaces ids (and the parentIds of nested group layers) through
  /// [newIds]. The root layer keeps its parentId: the copy is a sibling.
  static void _remapIds(Object? j, Map<String, dynamic> newIds, bool root) {
    if (j is Map<String, dynamic>) {
      for (final k in j.keys.toList()) {
        final v = j[k];
        if (k == 'id' && v is String) {
          j[k] = newIds[v];
        } else if (k == 'parentId' && v is String) {
          if (!root && newIds.containsKey(v)) j[k] = newIds[v];
        } else {
          _remapIds(v, newIds, false);
        }
      }
    } else if (j is List) {
      for (final e in j) {
        _remapIds(e, newIds, false);
      }
    }
  }

  /// Copy of [layer] with every id replaced through op.newIds, after checking
  /// that the map covers exactly the subtree's ids with fresh, unique ULIDs.
  Map<String, dynamic> _copyWithNewIds(
    Map<String, dynamic> layer,
    Map<String, dynamic> op,
  ) {
    final raw = op['newIds'];
    if (raw is! Map) _fail('newIds must be an object');
    final newIds = raw.cast<String, dynamic>();
    final olds = <String>[];
    _collectIds(layer, olds);
    final oldSet = olds.toSet();
    for (final id in olds) {
      if (!newIds.containsKey(id)) _fail('newIds: no new id for $id');
    }
    final all = <String>[];
    _collectIds(doc, all);
    final used = all.toSet();
    final seen = <String>{};
    for (final e in newIds.entries) {
      if (!oldSet.contains(e.key)) _fail('newIds: unknown id ${e.key}');
      final v = e.value;
      if (v is! String || !_isUlid(v)) {
        _fail('newIds: invalid new id for ${e.key}');
      }
      if (!seen.add(v)) _fail('newIds: duplicate new id $v');
      if (used.contains(v)) _fail('newIds: id already in use $v');
    }
    final copy = _clone(layer) as Map<String, dynamic>;
    _remapIds(copy, newIds, true);
    return copy;
  }

  static Map<String, dynamic>? _siblingById(
    List<dynamic> container,
    String id,
  ) {
    for (final s in container) {
      if ((s as Map)['id'] == id) return s as Map<String, dynamic>;
    }
    return null;
  }

  static const _blendModes = {
    'normal', 'multiply', 'screen', 'overlay', 'add', 'darken', 'lighten', //
    'difference', 'softLight', 'hardLight', 'colorDodge', 'colorBurn', 'hue',
    'saturation', 'color', 'luminosity',
  };

  /// Validates layer.update's `set` for the layer [layerId] in [container].
  /// null clears an optional field (label, blendMode, parentId).
  void _validateUpdate(
    Map<String, dynamic> set,
    List<dynamic> container,
    String layerId,
  ) {
    for (final e in set.entries) {
      final k = e.key, v = e.value;
      switch (k) {
        case 'name':
          if (v is! String) _fail('name must be a string');
        case 'visible' || 'locked':
          if (v is! bool) _fail('$k must be a boolean');
        case 'label':
          if (v == null) continue;
          if (v is! int || v < 0 || v > 15) {
            _fail('label must be an integer 0..15');
          }
        case 'blendMode':
          if (v == null) continue;
          if (v is! String || !_blendModes.contains(v)) {
            _fail('unknown blendMode');
          }
        case 'parentId':
          if (v == null) continue;
          if (v is! String) _fail('parentId must be a string or null');
          if (v == layerId) _fail('layer cannot be its own parent');
          if (_siblingById(container, v) == null) {
            _fail('parent must be a sibling layer: $v');
          }
          // Walk up from the new parent; reaching the layer means a cycle.
          var cur = v;
          for (var steps = 0; steps <= container.length; steps++) {
            if (cur == layerId) _fail('parenting cycle');
            final next = _siblingById(container, cur)?['parentId'];
            if (next is! String) break;
            cur = next;
          }
        default:
          _fail('layer.update: unknown field $k');
      }
    }
  }

  Map<String, dynamic> apply(Map<String, dynamic> op) {
    final name = op['op'];
    if (name is! String) _fail('op must be an object with a string "op"');
    switch (name) {
      case 'layer.add':
        final layer = op['layer'] as Map<String, dynamic>;
        final id = layer['id'] as String;
        if (_exists(id)) _fail('duplicate layer id $id');
        final t = layer['time'] as Map<String, dynamic>;
        if ((t['in'] as int) >= (t['out'] as int)) _fail('in must be < out');
        final List<dynamic> arr;
        if (op['groupId'] != null) {
          final g = _layer(op['groupId'] as String);
          if (g['kind'] != 'group') _fail('groupId is not a group');
          arr = g['layers'] as List<dynamic>;
        } else {
          final comp = (doc['compositions'] as List)
              .cast<Map<String, dynamic>>()
              .where((c) => c['id'] == op['compositionId']);
          if (comp.isEmpty) {
            _fail('composition not found: ${op['compositionId']}');
          }
          arr = comp.first['layers'] as List<dynamic>;
        }
        var level = 0;
        if (op['groupId'] != null) {
          for (final c in (doc['compositions'] as List)) {
            level = max(
              level,
              _groupLevel((c as Map)['layers'], op['groupId'] as String, 0),
            );
          }
        }
        if (level + _subtreeDepth(layer, _maxGroupNesting) > _maxGroupNesting) {
          _fail('groups may be nested at most $_maxGroupNesting deep');
        }
        final index = min((op['index'] as int?) ?? 0, arr.length);
        arr.insert(index, _clone(layer));
        return {'op': 'layer.remove', 'layerId': id};

      case 'layer.remove':
        final id = op['layerId'] as String;
        final r = _findLayer(id);
        for (final s in r.container) {
          if ((s as Map)['parentId'] == id) {
            _fail('layer is a parent of ${s['id']}');
          }
        }
        final inverse = <String, dynamic>{
          'op': 'layer.add',
          'index': r.index,
          'layer': _clone(r.container[r.index]),
        };
        for (final c in doc['compositions'] as List) {
          if (identical((c as Map)['layers'], r.container)) {
            inverse['compositionId'] = c['id'];
          }
        }
        if (!inverse.containsKey('compositionId')) {
          void owner(List<dynamic> layers) {
            for (final l in layers.cast<Map<String, dynamic>>()) {
              if (l['layers'] is List) {
                if (identical(l['layers'], r.container)) {
                  inverse['groupId'] = l['id'];
                }
                owner(l['layers'] as List<dynamic>);
              }
            }
          }

          for (final c in doc['compositions'] as List) {
            owner((c as Map)['layers'] as List<dynamic>);
          }
        }
        r.container.removeAt(r.index);
        return inverse;

      case 'layer.move':
        final l = _layer(op['layerId'] as String);
        if (l['locked'] == true) _fail('layer is locked');
        final time = l['time'] as Map<String, dynamic>;
        final old = time['offset'];
        time['offset'] = op['offset'] as int;
        return {'op': 'layer.move', 'layerId': op['layerId'], 'offset': old};

      case 'layer.trim':
        final l = _layer(op['layerId'] as String);
        if (l['locked'] == true) _fail('layer is locked');
        final t = l['time'] as Map<String, dynamic>;
        final inT = (op['in'] ?? t['in']) as int,
            outT = (op['out'] ?? t['out']) as int;
        if (inT >= outT) _fail('in must be < out');
        final inverse = {
          'op': 'layer.trim',
          'layerId': op['layerId'],
          'in': t['in'],
          'out': t['out'],
        };
        t['in'] = inT;
        t['out'] = outT;
        return inverse;

      case 'prop.set' || 'prop.replace':
        final layerId = op['layerId'] as String, path = op['prop'] as String;
        final (parent, key) = _prop(_layer(layerId), path);
        final current = parent[key] as Map<String, dynamic>;
        if (name == 'prop.set' && !_sameShape(_sample(current), op['value'])) {
          _fail('value type mismatch');
        }
        final inverse = {
          'op': 'prop.replace',
          'layerId': layerId,
          'prop': path,
          'json': _clone(current),
        };
        parent[key] = name == 'prop.set'
            ? {'value': _clone(op['value'])}
            : _clone(op['json']);
        return inverse;

      case 'key.set':
        final layerId = op['layerId'] as String, path = op['prop'] as String;
        final (parent, key) = _prop(_layer(layerId), path);
        final current = parent[key] as Map<String, dynamic>;
        if (!_sameShape(_sample(current), op['v'])) {
          _fail('value type mismatch');
        }
        final interp = (op['interp'] as String?) ?? 'linear';
        if (interp == 'bezier') {
          final e = op['ease'];
          if (e is! List || e.length != 4) _fail('bezier key needs ease[4]');
          final x1 = (e[0] as num).toDouble(), x2 = (e[2] as num).toDouble();
          if (x1 < 0 || x1 > 1 || x2 < 0 || x2 > 1) {
            _fail('ease x must be in [0, 1]');
          }
        }
        final inverse = {
          'op': 'prop.replace',
          'layerId': layerId,
          'prop': path,
          'json': _clone(current),
        };
        final k = <String, dynamic>{
          'id': op['keyId'],
          't': op['t'] as int,
          'v': _clone(op['v']),
          'interp': interp,
        };
        if (op['ease'] != null) k['ease'] = _clone(op['ease']);
        if (!current.containsKey('keys')) parent[key] = {'keys': <dynamic>[]};
        final keys =
            (parent[key] as Map<String, dynamic>)['keys'] as List<dynamic>;
        final t = k['t'] as int;
        final at = keys.indexWhere((e) => ((e as Map)['t'] as int) >= t);
        if (at >= 0 && (keys[at] as Map)['t'] == t) {
          k['id'] = (keys[at] as Map)['id'];
          keys[at] = k;
        } else {
          keys.insert(at < 0 ? keys.length : at, k);
        }
        return inverse;

      case 'key.remove':
        final layerId = op['layerId'] as String, path = op['prop'] as String;
        final (parent, key) = _prop(_layer(layerId), path);
        final current = parent[key] as Map<String, dynamic>;
        final keys = current['keys'];
        if (keys is! List) _fail('property is not animated');
        final i = keys.indexWhere((e) => (e as Map)['t'] == op['t']);
        if (i < 0) _fail('no key at t');
        final inverse = {
          'op': 'prop.replace',
          'layerId': layerId,
          'prop': path,
          'json': _clone(current),
        };
        if (keys.length == 1) {
          parent[key] = {'value': _clone((keys[i] as Map)['v'])};
        } else {
          keys.removeAt(i);
        }
        return inverse;

      case 'layer.split':
        final layerId = _stringField(op, 'layerId');
        final at = _intField(op, 'at');
        final r = _findLayer(layerId);
        final l = r.container[r.index] as Map<String, dynamic>;
        if (l['locked'] == true) _fail('layer is locked');
        final t = l['time'] as Map<String, dynamic>;
        final inT = t['in'] as int, outT = t['out'] as int;
        if (!(inT < at && at < outT)) {
          _fail('split point must be inside (in, out)');
        }
        final copy = _copyWithNewIds(l, op);
        (copy['time'] as Map<String, dynamic>)['in'] = at;
        t['out'] = at;
        r.container.insert(r.index, copy); // above the original
        return {
          'op': 'ops.batch',
          'ops': [
            {'op': 'layer.remove', 'layerId': copy['id']},
            {'op': 'layer.trim', 'layerId': layerId, 'in': inT, 'out': outT},
          ],
        };

      case 'layer.duplicate':
        final layerId = _stringField(op, 'layerId');
        final r = _findLayer(layerId);
        var index = r.index; // default: directly above the original
        if (op.containsKey('index')) {
          final i = _intField(op, 'index');
          if (i < 0 || i > r.container.length) _fail('index out of range');
          index = i;
        }
        final copy = _copyWithNewIds(
          r.container[r.index] as Map<String, dynamic>,
          op,
        );
        r.container.insert(index, copy);
        return {'op': 'layer.remove', 'layerId': copy['id']};

      case 'layer.reorder':
        final layerId = _stringField(op, 'layerId');
        final i = _intField(op, 'index');
        final r = _findLayer(layerId);
        if (i < 0 || i >= r.container.length) _fail('index out of range');
        final l = r.container.removeAt(r.index);
        r.container.insert(i, l);
        return {'op': 'layer.reorder', 'layerId': layerId, 'index': r.index};

      case 'layer.update':
        final layerId = _stringField(op, 'layerId');
        final set = _field(op, 'set');
        if (set is! Map) _fail('set must be an object');
        final fields = set.cast<String, dynamic>();
        final r = _findLayer(layerId);
        _validateUpdate(fields, r.container, layerId);
        final l = r.container[r.index] as Map<String, dynamic>;
        final old = <String, dynamic>{};
        for (final e in fields.entries) {
          old[e.key] = _clone(l[e.key]); // null: the field was absent
          if (e.value == null) {
            l.remove(e.key);
          } else {
            l[e.key] = _clone(e.value);
          }
        }
        return {'op': 'layer.update', 'layerId': layerId, 'set': old};

      case 'ops.batch':
        final ops = _field(op, 'ops');
        if (ops is! List) _fail('ops must be an array');
        final inverses = <Map<String, dynamic>>[];
        try {
          for (final o in ops) {
            if (o is! Map) _fail('op must be an object');
            inverses.add(apply(o.cast<String, dynamic>()));
          }
        } catch (_) {
          for (final inv in inverses.reversed) {
            apply(inv);
          }
          rethrow;
        }
        return {'op': 'ops.batch', 'ops': inverses.reversed.toList()};

      default:
        _fail('unknown op $name');
    }
  }
}
