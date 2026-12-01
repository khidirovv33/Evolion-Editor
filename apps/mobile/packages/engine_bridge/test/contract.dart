// Behaviour every EvoEngine implementation must share. Run against
// FakeEngine (always) and FfiEngine (when the native library is available),
// so the fake used by UI tests cannot drift from the real engine.
import 'package:engine_bridge/engine_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

const _layerId = '01JH0000000000000000000001';

Map<String, dynamic> _textLayer() => {
  'id': _layerId,
  'kind': 'text',
  'name': 'Заголовок',
  'visible': true,
  'locked': false,
  'time': {'offset': 0, 'in': 0, 'out': 3 * ticksPerSecond},
  'transform': {
    'anchor': {
      'value': [0, 0],
    },
    'position': {
      'value': [540, 960],
    },
    'scale': {
      'value': [1, 1],
    },
    'rotation': {'value': 0},
    'opacity': {'value': 1},
  },
  'text': {
    'content': {'value': 'EVOLION'},
    'font': {'family': 'Inter', 'weight': 700, 'italic': false},
    'size': {'value': 120},
    'color': {
      'value': [1, 1, 1, 1],
    },
    'align': 'center',
  },
};

void runContract(String name, EvoEngine Function() makeEngine) {
  group(name, () {
    late EvoEngine engine;
    late EvoProject project;
    late String compId;

    setUp(() {
      engine = makeEngine();
      project = engine.createProject(
        const ProjectSettings(name: 'Контракт', width: 1080, height: 1920),
      );
      compId = project.document()['mainCompositionId'] as String;
    });

    tearDown(() {
      project.close();
      engine.dispose();
    });

    Tx addLayer() => Tx('добавление текста', [
      {
        'op': 'layer.add',
        'compositionId': compId,
        'index': 0,
        'layer': _textLayer(),
      },
    ]);

    test('new project has settings and an empty main composition', () {
      final doc = project.document();
      expect(doc['meta']['name'], 'Контракт');
      expect(doc['settings']['compositing'], 'gamma');
      final comp = (doc['compositions'] as List).first as Map;
      expect(comp['width'], 1080);
      expect(comp['layers'], isEmpty);
      expect(project.revision, 0);
      expect(engine.listProjects().map((p) => p.name), contains('Контракт'));
    });

    test('apply returns the inverse; object() reads one layer', () {
      final inverse = project.apply(addLayer());
      expect((inverse['ops'] as List).first['op'], 'layer.remove');
      expect(project.revision, 1);
      expect(project.object(_layerId)['name'], 'Заголовок');
    });

    test('rejected operation throws and leaves the project unchanged', () {
      project.apply(addLayer());
      final before = project.document();
      expect(
        () => project.apply(
          const Tx('bad', [
            {'op': 'layer.trim', 'layerId': _layerId, 'in': 5, 'out': 1},
          ]),
        ),
        throwsA(
          isA<EngineException>().having(
            (e) => e.status,
            'status',
            EvoStatus.invalidOperation,
          ),
        ),
      );
      expect(project.document()['compositions'], before['compositions']);
      expect(project.revision, 1);
    });

    test('undo/redo return labels and restore state', () {
      project.apply(addLayer());
      project.apply(
        const Tx('сдвиг', [
          {'op': 'layer.move', 'layerId': _layerId, 'offset': 1000},
        ]),
      );
      expect(project.canUndo, isTrue);
      expect(project.undo(), 'сдвиг');
      expect(project.object(_layerId)['time']['offset'], 0);
      expect(project.canRedo, isTrue);
      expect(project.redo(), 'сдвиг');
      expect(project.object(_layerId)['time']['offset'], 1000);
    });

    test('gesture: many live ops, one undo step; cancel restores', () {
      project.apply(addLayer());
      final rev = project.revision;
      project.beginGesture('перемещение');
      expect(
        () => project.beginGesture('второй'),
        throwsA(
          isA<EngineException>().having(
            (e) => e.status,
            'status',
            EvoStatus.busy,
          ),
        ),
      );
      for (var i = 1; i <= 10; i++) {
        project.gestureApply({
          'op': 'prop.set',
          'layerId': _layerId,
          'prop': 'transform.position',
          'value': [540 + i, 960],
        });
      }
      project.endGesture(commit: true);
      expect(project.revision, rev + 1);
      expect(project.object(_layerId)['transform']['position']['value'], [
        550,
        960,
      ]);
      expect(project.undo(), 'перемещение');
      expect(project.object(_layerId)['transform']['position']['value'], [
        540,
        960,
      ]);

      project.beginGesture('отмена');
      project.gestureApply({
        'op': 'layer.move',
        'layerId': _layerId,
        'offset': 77,
      });
      project.endGesture(commit: false);
      expect(project.object(_layerId)['time']['offset'], 0);
    });

    test('keyframes: set creates animation, same time updates, last removal makes static', () {
      project.apply(addLayer());
      Map<String, dynamic> opacity() =>
          project.object(_layerId)['transform']['opacity']
              as Map<String, dynamic>;
      Map<String, dynamic> key(String id, int t, num v) => {
        'op': 'key.set',
        'layerId': _layerId,
        'prop': 'transform.opacity',
        'keyId': id,
        't': t,
        'v': v,
      };
      project.apply(
        Tx('k', [
          key('01JK0000000000000000000001', 0, 0),
          key('01JK0000000000000000000002', 100, 1),
        ]),
      );
      expect((opacity()['keys'] as List).length, 2);
      project.apply(Tx('k', [key('01JK0000000000000000000003', 100, 0.5)]));
      expect(
        (opacity()['keys'] as List)[1]['id'],
        '01JK0000000000000000000002',
      );
      project.apply(
        const Tx('rm', [
          {
            'op': 'key.remove',
            'layerId': _layerId,
            'prop': 'transform.opacity',
            't': 0,
          },
          {
            'op': 'key.remove',
            'layerId': _layerId,
            'prop': 'transform.opacity',
            't': 100,
          },
        ]),
      );
      expect(opacity(), {'value': 0.5});
    });

    // ---- Step-06 operations (PROJECT_MODEL.md §9.1) ------------------------

    List<dynamic> layers() =>
        (project.document()['compositions'] as List).first['layers'] as List;
    Object? comps() => project.document()['compositions'];

    void expectRejected(Map<String, dynamic> op) {
      final before = comps();
      final rev = project.revision;
      expect(
        () => project.apply(Tx('rejected', [op])),
        throwsA(
          isA<EngineException>().having(
            (e) => e.status,
            'status',
            EvoStatus.invalidOperation,
          ),
        ),
        reason: '$op',
      );
      expect(comps(), before, reason: '$op');
      expect(project.revision, rev);
    }

    /// Applies [ops] as one transaction and checks undo restores the exact
    /// previous state and redo reproduces the new one.
    Map<String, dynamic> applyUndoRedo(List<Map<String, dynamic>> ops) {
      final before = comps();
      final inverse = project.apply(Tx('op', ops));
      final after = comps();
      project.undo();
      expect(comps(), before);
      project.redo();
      expect(comps(), after);
      return (inverse['ops'] as List).first as Map<String, dynamic>;
    }

    // Text layer with two opacity keys + a second layer below it.
    const keyA = '01JK0000000000000000000001',
        keyB = '01JK0000000000000000000002';
    const layer2 = '01JH0000000000000000000002';
    void setUpTwoLayers() {
      project.apply(addLayer());
      project.apply(
        Tx('setup', [
          for (final (id, t) in [(keyA, 0), (keyB, ticksPerSecond)])
            {
              'op': 'key.set',
              'layerId': _layerId,
              'prop': 'transform.opacity',
              'keyId': id,
              't': t,
              'v': 1,
            },
          {
            'op': 'layer.add',
            'compositionId': compId,
            'index': 1,
            'layer': {..._textLayer(), 'id': layer2, 'name': 'Второй'},
          },
        ]),
      );
    }

    const newLayer = '01JN0000000000000000000001',
        newKeyA = '01JN0000000000000000000002',
        newKeyB = '01JN0000000000000000000003';
    const newIds = {_layerId: newLayer, keyA: newKeyA, keyB: newKeyB};

    test('layer.split: copy above with new ids, undo restores', () {
      setUpTwoLayers();
      final inverse = applyUndoRedo([
        {
          'op': 'layer.split',
          'layerId': _layerId,
          'at': ticksPerSecond,
          'newIds': newIds,
        },
      ]);
      expect(inverse, {
        'op': 'ops.batch',
        'ops': [
          {'op': 'layer.remove', 'layerId': newLayer},
          {
            'op': 'layer.trim',
            'layerId': _layerId,
            'in': 0,
            'out': 3 * ticksPerSecond,
          },
        ],
      });
      final ls = layers();
      expect(ls.map((l) => l['id']), [newLayer, _layerId, layer2]);
      expect(ls[0]['time'], {
        'offset': 0,
        'in': ticksPerSecond,
        'out': 3 * ticksPerSecond,
      });
      expect(ls[1]['time']['out'], ticksPerSecond);
      final keys = ls[0]['transform']['opacity']['keys'] as List;
      expect(keys.map((k) => k['id']), [newKeyA, newKeyB]);
      expect(keys.map((k) => k['t']), [0, ticksPerSecond]);
    });

    test('layer.split rejections', () {
      setUpTwoLayers();
      Map<String, dynamic> split(Object at, Map<String, dynamic> ids) => {
        'op': 'layer.split',
        'layerId': _layerId,
        'at': at,
        'newIds': ids,
      };
      expectRejected(split(0, newIds)); // at == in
      expectRejected(split(3 * ticksPerSecond, newIds)); // at == out
      expectRejected(split(4 * ticksPerSecond, newIds));
      expectRejected(split('1', newIds));
      expectRejected({'op': 'layer.split', 'layerId': _layerId, 'at': 5});
      expectRejected(split(5, {_layerId: newLayer, keyA: newKeyA})); // unmapped
      expectRejected(split(5, {...newIds, layer2: newLayer})); // extra id
      expectRejected(split(5, {...newIds, keyB: newKeyA})); // duplicate
      expectRejected(split(5, {...newIds, keyB: 'not-a-ulid'}));
      expectRejected(split(5, {...newIds, keyB: '01jn0000000000000000000003'}));
      expectRejected(split(5, {...newIds, keyB: layer2})); // already used
      expectRejected(split(5, {...newIds, keyB: compId})); // already used
      project.apply(
        const Tx('lock', [
          {
            'op': 'layer.update',
            'layerId': _layerId,
            'set': {'locked': true},
          },
        ]),
      );
      expectRejected(split(5, newIds));
      expectRejected({'op': 'layer.move', 'layerId': _layerId, 'offset': 1});
      expectRejected({'op': 'layer.trim', 'layerId': _layerId, 'out': 9});
    });

    test('layer.duplicate: above by default or at index, keeps parentId', () {
      setUpTwoLayers();
      project.apply(
        const Tx('parent + lock', [
          {
            'op': 'layer.update',
            'layerId': _layerId,
            'set': {'parentId': layer2, 'locked': true},
          },
        ]),
      );
      final inverse = applyUndoRedo([
        {'op': 'layer.duplicate', 'layerId': _layerId, 'newIds': newIds},
      ]);
      expect(inverse, {'op': 'layer.remove', 'layerId': newLayer});
      var ls = layers();
      expect(ls.map((l) => l['id']), [newLayer, _layerId, layer2]);
      expect(ls[0]['parentId'], layer2);
      expect(ls[0]['name'], 'Заголовок');
      project.undo();

      applyUndoRedo([
        {
          'op': 'layer.duplicate',
          'layerId': _layerId,
          'newIds': newIds,
          'index': 2,
        },
      ]);
      ls = layers();
      expect(ls.map((l) => l['id']), [_layerId, layer2, newLayer]);
      project.undo();

      Map<String, dynamic> dup(Object index, Map<String, dynamic> ids) => {
        'op': 'layer.duplicate',
        'layerId': _layerId,
        'newIds': ids,
        'index': index,
      };
      expectRejected(dup(3, newIds));
      expectRejected(dup(-1, newIds));
      expectRejected(dup(0, {_layerId: newLayer}));
      expectRejected(dup(0, {...newIds, _layerId: keyA}));
    });

    test('layer.reorder: within the container, no clamping', () {
      setUpTwoLayers();
      final inverse = applyUndoRedo([
        {'op': 'layer.reorder', 'layerId': _layerId, 'index': 1},
      ]);
      expect(inverse, {'op': 'layer.reorder', 'layerId': _layerId, 'index': 0});
      expect(layers().map((l) => l['id']), [layer2, _layerId]);
      expectRejected({'op': 'layer.reorder', 'layerId': _layerId, 'index': 2});
      expectRejected({'op': 'layer.reorder', 'layerId': _layerId, 'index': -1});
      expectRejected({'op': 'layer.reorder', 'layerId': _layerId});
      expectRejected({
        'op': 'layer.reorder',
        'layerId': '01JH0000000000000000000099',
        'index': 0,
      });
    });

    test('layer.update: an empty name is valid (schema) and undoes', () {
      setUpTwoLayers();
      applyUndoRedo([
        {
          'op': 'layer.update',
          'layerId': _layerId,
          'set': {'name': ''},
        },
      ]);
      project.apply(
        Tx('пустое имя', [
          {
            'op': 'layer.update',
            'layerId': _layerId,
            'set': {'name': ''},
          },
        ]),
      );
      project.apply(
        Tx('новое имя', [
          {
            'op': 'layer.update',
            'layerId': _layerId,
            'set': {'name': 'Имя'},
          },
        ]),
      );
      expect(project.undo(), 'новое имя');
      expect(project.canUndo, isTrue);
    });

    test('layer.update: sets fields, undo restores and removes added ones', () {
      setUpTwoLayers();
      final inverse = applyUndoRedo([
        {
          'op': 'layer.update',
          'layerId': _layerId,
          'set': {
            'name': 'Новое',
            'visible': false,
            'locked': true,
            'label': 4,
            'blendMode': 'multiply',
            'parentId': layer2,
          },
        },
      ]);
      expect(inverse, {
        'op': 'layer.update',
        'layerId': _layerId,
        'set': {
          'name': 'Заголовок',
          'visible': true,
          'locked': false,
          'label': null,
          'blendMode': null,
          'parentId': null,
        },
      });
      final l = layers().first as Map;
      expect(l['name'], 'Новое');
      expect(l['visible'], false);
      expect(l['locked'], true);
      expect(l['label'], 4);
      expect(l['blendMode'], 'multiply');
      expect(l['parentId'], layer2);
      // Locked layers can still be updated (and unlocked); null clears.
      applyUndoRedo([
        {
          'op': 'layer.update',
          'layerId': _layerId,
          'set': {'locked': false, 'label': null, 'parentId': null},
        },
      ]);
      final u = layers().first as Map;
      expect(u['locked'], false);
      expect(u.containsKey('label'), isFalse);
      expect(u.containsKey('parentId'), isFalse);
    });

    test('layer.update rejections', () {
      setUpTwoLayers();
      Map<String, dynamic> upd(String id, Map<String, dynamic> set) => {
        'op': 'layer.update',
        'layerId': id,
        'set': set,
      };
      for (final set in <Map<String, dynamic>>[
        {'name': 3},
        {'name': null},
        {'visible': 'yes'},
        {'locked': 1},
        {'label': 16},
        {'label': -1},
        {'label': 1.5},
        {'blendMode': 'bogus'},
        {'parentId': _layerId}, // itself
        {'parentId': '01JH0000000000000000000099'}, // not a sibling
        {'parentId': 5},
        {'solo': true}, // unknown field
      ]) {
        expectRejected(upd(_layerId, set));
      }
      expectRejected({'op': 'layer.update', 'layerId': _layerId, 'set': 1});
      project.apply(
        Tx('parent', [
          upd(_layerId, {'parentId': layer2}),
        ]),
      );
      expectRejected(upd(layer2, {'parentId': _layerId})); // cycle
    });

    test('layer.add refuses groups nested deeper than 32', () {
      Map<String, dynamic> group(int n, Object? child) => {
        'id': '01JH00000000000000000G${n.toString().padLeft(4, '0')}',
        'kind': 'group',
        'name': 'g',
        'visible': true,
        'locked': false,
        'time': {'offset': 0, 'in': 0, 'out': ticksPerSecond},
        'transform': <String, dynamic>{},
        'layers': [?child],
      };
      Map<String, dynamic> nest(int depth, int base) {
        Map<String, dynamic>? g;
        for (var i = 0; i < depth; i++) {
          g = group(base + i, g);
        }
        return g!;
      }

      Tx add(Map<String, dynamic> layer, {String? groupId}) => Tx('add', [
        {
          'op': 'layer.add',
          if (groupId == null) 'compositionId': compId,
          'groupId': ?groupId,
          'index': 0,
          'layer': layer,
        },
      ]);
      project.apply(add(nest(32, 0)));
      final rev = project.revision;
      expect(
        () => project.apply(add(nest(33, 100))),
        throwsA(
          isA<EngineException>().having(
            (e) => e.status,
            'status',
            EvoStatus.invalidOperation,
          ),
        ),
      );
      // The innermost of the 32 is at level 32: nothing more fits inside.
      expect(
        () => project.apply(
          add(group(9000, null), groupId: '01JH00000000000000000G0000'),
        ),
        throwsA(isA<EngineException>()),
      );
      expect(project.revision, rev);
    });

    test('ops.batch: in order, inverse reversed, atomic, nestable', () {
      setUpTwoLayers();
      final inverse = applyUndoRedo([
        {
          'op': 'ops.batch',
          'ops': [
            {'op': 'layer.move', 'layerId': _layerId, 'offset': 10},
            {
              'op': 'ops.batch',
              'ops': [
                {'op': 'layer.reorder', 'layerId': layer2, 'index': 0},
                {
                  'op': 'layer.update',
                  'layerId': layer2,
                  'set': {'name': 'Верх'},
                },
              ],
            },
          ],
        },
      ]);
      expect(inverse['op'], 'ops.batch');
      final inv = inverse['ops'] as List;
      expect(inv.map((o) => o['op']), ['ops.batch', 'layer.move']);
      expect((inv[0]['ops'] as List).map((o) => o['op']), [
        'layer.update',
        'layer.reorder',
      ]);
      expect(layers().map((l) => l['name']), ['Верх', 'Заголовок']);

      expectRejected({
        'op': 'ops.batch',
        'ops': [
          {'op': 'layer.move', 'layerId': _layerId, 'offset': 99},
          {
            'op': 'ops.batch',
            'ops': [
              {'op': 'layer.reorder', 'layerId': layer2, 'index': 1},
              {'op': 'layer.reorder', 'layerId': layer2, 'index': 5},
            ],
          },
        ],
      });
      expectRejected({'op': 'ops.batch', 'ops': 'x'});
      expectRejected({
        'op': 'ops.batch',
        'ops': [
          {
            'op': 'layer.update',
            'layerId': _layerId,
            'set': {'visible': false},
          },
          42,
        ],
      });
      expectRejected({'op': 42});
    });

    test('events: projectChanged after apply', () async {
      final events = <EngineEvent>[];
      final sub = engine.events.listen(events.add);
      project.apply(addLayer());
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(
        events.any(
          (e) =>
              e.type == EngineEventType.projectChanged &&
              e.data['revision'] == 1,
        ),
        isTrue,
      );
    });

    test('reopen keeps the edits (save + open)', () {
      project.apply(addLayer());
      project.save();
      final path = engine
          .listProjects()
          .firstWhere((p) => p.name == 'Контракт')
          .path;
      project.close();
      project = engine.openProject(path);
      expect(project.object(_layerId)['name'], 'Заголовок');
    });
  });
}
