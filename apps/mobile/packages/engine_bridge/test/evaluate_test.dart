// EvoProject.evaluate (PROJECT_MODEL §9.2): the C++ engine through FFI must
// give the same values as FakeEngine's Dart evaluator for the same edits.
// Runs when EVO_ENGINE_LIB points to the native library (see
// engine_contract_test.dart); skipped otherwise.
import 'dart:io';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

final String? _nativeLib = Platform.environment['EVO_ENGINE_LIB'];

const _sec = ticksPerSecond;
const _groupId = '01JH00000000000000000000G1';
const _childId = '01JH00000000000000000000C1';
const _child2Id = '01JH00000000000000000000C2';
const _textId = '01JH00000000000000000000T1';
const _solidId = '01JH00000000000000000000S1';

Map<String, dynamic> _transform({
  List<num> anchor = const [0, 0],
  List<num> position = const [540, 960],
  List<num> scale = const [1, 1],
  num rotation = 0,
  num opacity = 1,
}) => {
  'anchor': {'value': anchor},
  'position': {'value': position},
  'scale': {'value': scale},
  'rotation': {'value': rotation},
  'opacity': {'value': opacity},
};

Map<String, dynamic> _text(
  String id, {
  required Map<String, dynamic> time,
  required Map<String, dynamic> transform,
  String? parentId,
}) => {
  'id': id,
  'kind': 'text',
  'name': 'Текст $id',
  'visible': true,
  'locked': false,
  'time': time,
  'parentId': ?parentId,
  'transform': transform,
  'text': {
    'content': {'value': 'EVOLION'},
    'font': {'family': 'Inter', 'weight': 700, 'italic': false},
    'size': {'value': 120},
    'color': {
      'value': [1, 0.5, 0.25, 1],
    },
    'align': 'center',
  },
};

Map<String, dynamic> _key(
  String layerId,
  String prop,
  String keyId,
  int t,
  Object v, {
  String interp = 'linear',
  List<num>? ease,
}) => {
  'op': 'key.set',
  'layerId': layerId,
  'prop': prop,
  'keyId': keyId,
  't': t,
  'v': v,
  'interp': interp,
  'ease': ?ease,
};

/// The same edits for both engines; only the composition id differs.
void _edit(EvoProject p) {
  final compId = p.document()['mainCompositionId'] as String;

  // Group with a rotating, scaled transform and two children, the second
  // parented to the first.
  p.apply(
    Tx('группа', [
      {
        'op': 'layer.add',
        'compositionId': compId,
        'index': 0,
        'layer': {
          'id': _groupId,
          'kind': 'group',
          'name': 'Группа',
          'visible': true,
          'locked': false,
          'time': {'offset': _sec ~/ 2, 'in': 0, 'out': 4 * _sec},
          'transform': _transform(
            anchor: [10, -20],
            position: [300, 400],
            scale: [1.5, 0.75],
            rotation: 15,
            opacity: 0.8,
          ),
          'layers': <Object>[],
        },
      },
      {
        'op': 'layer.add',
        'groupId': _groupId,
        'index': 0,
        'layer': _text(
          _childId,
          time: {'offset': _sec ~/ 4, 'in': _sec ~/ 10, 'out': 3 * _sec},
          transform: _transform(position: [50, 60], rotation: -30),
        ),
      },
      {
        'op': 'layer.add',
        'groupId': _groupId,
        'index': 1,
        'layer': _text(
          _child2Id,
          time: {'offset': 0, 'in': 0, 'out': 5 * _sec},
          transform: _transform(position: [-40, 25], scale: [2, 2]),
          parentId: _childId,
        ),
      },
    ]),
  );
  p.apply(
    Tx('ключи группы', [
      _key(_groupId, 'transform.rotation', '01JH0000000000000000000K01', 0, 0),
      _key(
        _groupId,
        'transform.rotation',
        '01JH0000000000000000000K02',
        3 * _sec,
        270,
        interp: 'hold',
      ),
      _key(
        _childId,
        'transform.position',
        '01JH0000000000000000000K03',
        0,
        [0, 0],
        interp: 'bezier',
        ease: [0.42, 0, 0.58, 1],
      ),
      _key(_childId, 'transform.position', '01JH0000000000000000000K04', _sec, [
        200,
        -100,
      ]),
    ]),
  );

  // Text with keyframes on position and opacity (incl. bezier with overshoot)
  // and colour, plus a solid parented to it.
  p.apply(
    Tx('текст', [
      {
        'op': 'layer.add',
        'compositionId': compId,
        'index': 0,
        'layer': _text(
          _textId,
          time: {'offset': 0, 'in': 0, 'out': 5 * _sec},
          transform: _transform(anchor: [12, 34]),
        ),
      },
      {
        'op': 'layer.add',
        'compositionId': compId,
        'index': 0,
        'layer': {
          'id': _solidId,
          'kind': 'solid',
          'name': 'Плашка',
          'visible': true,
          'locked': false,
          'time': {'offset': _sec, 'in': 0, 'out': 2 * _sec},
          'parentId': _textId,
          'transform': _transform(position: [100, 0], scale: [0.5, 2]),
          'color': {
            'value': [0, 0, 1, 1],
          },
          'width': 200,
          'height': 100,
        },
      },
    ]),
  );
  p.apply(
    Tx('ключи текста', [
      _key(
        _textId,
        'transform.position',
        '01JH0000000000000000000K11',
        0,
        [100, 200],
        interp: 'bezier',
        ease: [0.25, 0.1, 0.25, 1],
      ),
      _key(
        _textId,
        'transform.position',
        '01JH0000000000000000000K12',
        _sec + _sec ~/ 3,
        [900, 1500],
      ),
      _key(
        _textId,
        'transform.position',
        '01JH0000000000000000000K13',
        3 * _sec,
        [540, 960],
        interp: 'hold',
      ),
      _key(
        _textId,
        'transform.position',
        '01JH0000000000000000000K14',
        4 * _sec,
        [0, 0],
      ),
      _key(
        _textId,
        'transform.opacity',
        '01JH0000000000000000000K15',
        _sec ~/ 2,
        0,
        interp: 'bezier',
        ease: [0.6, -0.5, 0.4, 1.6],
      ),
      _key(
        _textId,
        'transform.opacity',
        '01JH0000000000000000000K16',
        2 * _sec,
        1,
      ),
      _key(_textId, 'text.color', '01JH0000000000000000000K17', 0, [
        1,
        0,
        0,
        1,
      ]),
      _key(_textId, 'text.color', '01JH0000000000000000000K18', 2 * _sec, [
        0,
        0.5,
        1,
        0.5,
      ]),
      _key(
        _solidId,
        'color',
        '01JH0000000000000000000K19',
        0,
        [0, 0, 0, 1],
        interp: 'bezier',
        ease: [0.1, 0.9, 0.2, 1],
      ),
      _key(_solidId, 'color', '01JH0000000000000000000K1A', _sec, [1, 1, 1, 0]),
    ]),
  );

  // Timing edits, a committed gesture, undo/redo.
  p.apply(
    Tx('сдвиг', [
      {'op': 'layer.move', 'layerId': _groupId, 'offset': _sec ~/ 3},
      {
        'op': 'layer.trim',
        'layerId': _solidId,
        'in': _sec ~/ 5,
        'out': 3 * _sec,
      },
    ]),
  );
  p.beginGesture('масштаб');
  for (var i = 1; i <= 5; i++) {
    p.gestureApply({
      'op': 'prop.set',
      'layerId': _solidId,
      'prop': 'transform.scale',
      'value': [0.5 + i / 10, 2 - i / 10],
    });
  }
  p.endGesture(commit: true);
  p.apply(
    Tx('поворот', [
      {
        'op': 'prop.set',
        'layerId': _textId,
        'prop': 'transform.rotation',
        'value': 45,
      },
    ]),
  );
  p.undo();
  p.redo();
}

/// Sample times: a regular grid plus odd ticks around keys and edges.
List<int> _times() => [
  for (var t = -_sec; t <= 6 * _sec; t += _sec ~/ 37) t,
  for (final k in [0, _sec ~/ 2, _sec, 2 * _sec, 3 * _sec, 4 * _sec])
    for (final d in [-1, 0, 1, 7919]) k + d,
];

bool _close(double got, double want) =>
    (got - want).abs() <= 1e-6 * (want.abs() > 1 ? want.abs() : 1);

void _expectList(List<double>? got, List<double>? want, String what) {
  if (want == null) {
    expect(got, isNull, reason: what);
    return;
  }
  expect(got, isNotNull, reason: what);
  expect(got!.length, want.length, reason: what);
  for (var i = 0; i < want.length; i++) {
    expect(
      _close(got[i], want[i]),
      isTrue,
      reason: '$what[$i]: ${got[i]} vs ${want[i]}',
    );
  }
}

void _expectSame(EvaluatedLayer got, EvaluatedLayer want, String where) {
  expect(got.active, want.active, reason: '$where active');
  expect(got.local, want.local, reason: '$where local');
  _expectList(got.anchor, want.anchor, '$where anchor');
  _expectList(got.position, want.position, '$where position');
  _expectList(got.scale, want.scale, '$where scale');
  _expectList([got.rotation], [want.rotation], '$where rotation');
  _expectList([got.opacity], [want.opacity], '$where opacity');
  _expectList(got.world, want.world, '$where world');
  _expectList(got.color, want.color, '$where color');
}

void main() {
  final nativeLib = _nativeLib;
  if (nativeLib == null || !File(nativeLib).existsSync()) {
    test(
      'FfiEngine evaluate (skipped: set EVO_ENGINE_LIB to the native library)',
      () {},
      skip: true,
    );
    return;
  }

  late Directory root;
  late FakeEngine fakeEngine;
  late FfiEngine ffiEngine;
  late EvoProject fake, ffi;

  setUp(() {
    root = Directory.systemTemp.createTempSync('evolion_eval_');
    fakeEngine = FakeEngine();
    ffiEngine = FfiEngine.open(
      projectsDir: '${root.path}${Platform.pathSeparator}p',
      libraryPath: nativeLib,
    );
    const settings = ProjectSettings(name: 'Вычисление');
    fake = fakeEngine.createProject(settings);
    ffi = ffiEngine.createProject(settings);
  });

  tearDown(() {
    fake.close();
    ffi.close();
    fakeEngine.dispose();
    ffiEngine.dispose();
    root.deleteSync(recursive: true);
  });

  test('empty composition evaluates to no layers', () {
    expect(ffi.evaluate(0), isEmpty);
    expect(fake.evaluate(0), isEmpty);
  });

  test('FfiEngine.evaluate matches FakeEngine after the same edits', () {
    _edit(fake);
    _edit(ffi);
    final ids = {_groupId, _childId, _child2Id, _textId, _solidId};
    var active = 0, checked = 0;
    final seen = <String, Set<String>>{};
    for (final t in _times()) {
      final want = fake.evaluate(t), got = ffi.evaluate(t);
      expect(want.keys.toSet(), ids);
      expect(got.keys.toSet(), ids);
      for (final id in ids) {
        _expectSame(got[id]!, want[id]!, 't=$t $id');
        if (got[id]!.active) active++;
        seen.putIfAbsent(id, () => {}).add(got[id]!.world.join(','));
        checked++;
      }
    }
    // The comparison is not trivial: layers are active and actually move.
    expect(checked, greaterThan(1000));
    expect(active, greaterThan(300));
    for (final id in ids) {
      expect(seen[id]!.length, greaterThan(10), reason: id);
    }
  });

  test('evaluation follows a live gesture without a revision change', () {
    _edit(fake);
    _edit(ffi);
    final t = 2 * _sec;
    for (final p in [fake, ffi]) {
      p.evaluate(t); // warm any cache
      final revision = p.revision;
      p.beginGesture('перемещение');
      p.gestureApply({
        'op': 'prop.set',
        'layerId': _solidId,
        'prop': 'transform.position',
        'value': [321, 123],
      });
      expect(p.revision, revision);
      expect(p.evaluate(t)[_solidId]!.position, [321.0, 123.0]);
      p.endGesture(commit: false);
      expect(p.evaluate(t)[_solidId]!.position, [100.0, 0.0]);
    }
    _expectSame(ffi.evaluate(t)[_solidId]!, fake.evaluate(t)[_solidId]!, 't');
  });
}
