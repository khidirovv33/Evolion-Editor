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
        throwsA(isA<EngineException>()),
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
