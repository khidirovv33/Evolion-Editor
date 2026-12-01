import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion/app/engine_scope.dart';
import 'package:evolion/features/editor/editor_controller.dart';
import 'package:evolion/features/editor/editor_model.dart';
import 'package:evolion/features/editor/editor_screen.dart';
import 'package:evolion/features/editor/preview_view.dart';
import 'package:evolion/features/editor/timeline_view.dart';
import 'package:evolion/l10n/app_localizations.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _second = ticksPerSecond;

Future<EvoProject> _pumpEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final engine = FakeEngine();
  final project = engine.createProject(
    const ProjectSettings(name: 'Тест', width: 1080, height: 1920),
  );
  await tester.pumpWidget(
    EngineScope(
      engine: engine,
      real: false,
      child: MaterialApp(
        theme: EvoTheme.dark(),
        locale: const Locale('ru'),
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: EditorScreen(project: project),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return project;
}

EditorController _ctl(WidgetTester tester) =>
    tester.state<EditorScreenState>(find.byType(EditorScreen)).controller;

Finder get _timeline => find.byKey(const ValueKey('timeline'));

TimelinePainter _timelinePainter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(
                of: _timeline,
                matching: find.byType(CustomPaint),
              ),
            )
            .painter!
        as TimelinePainter;

List<PreviewItem> _previewItems(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byKey(const ValueKey('preview')),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as PreviewPainter)
        .items;

/// Timeline geometry as the painter sees it, in global coordinates.
({TimelineGeometry g, Offset origin}) _geo(WidgetTester tester) =>
    (g: _timelinePainter(tester).g, origin: tester.getTopLeft(_timeline));

Offset _barPoint(WidgetTester tester, int row, int t) {
  final (:g, :origin) = _geo(tester);
  return origin + Offset(g.x(t), g.rowTop(row) + TimelineGeometry.rowH / 2);
}

Future<String> _addText(WidgetTester tester) async {
  await tester.tap(find.text('Добавить'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Текст'));
  await tester.pumpAndSettle();
  return _ctl(tester).selectedId!;
}

Map<String, dynamic> _layer(EvoProject p, String id) => p.object(id);

List<Map<String, dynamic>> _keys(EvoProject p, String id, String prop) =>
    keysOf(propAt(_layer(p, id), prop));

Finder _slider(String label) => find.descendant(
  of: find.byKey(ValueKey('prop-$label')),
  matching: find.byType(Slider),
);

Finder _diamond(String label) => find.descendant(
  of: find.byKey(ValueKey('prop-$label')),
  matching: find.byType(EvoKeyframeButton),
);

Future<void> _openTool(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> _closePanel(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Готово'));
  await tester.pumpAndSettle();
}

/// Drags in small steps so the scale recognizer reports updates.
Future<void> _dragFrom(WidgetTester tester, Offset from, Offset by) async {
  final gesture = await tester.startGesture(from);
  await tester.pump();
  const steps = 8;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(by / steps.toDouble());
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('add text: it appears in the timeline and the preview', (
    tester,
  ) async {
    await _pumpEditor(tester);
    expect(find.text('Пока нет слоёв. Нажмите «Добавить».'), findsOneWidget);
    final id = await _addText(tester);

    final rows = _timelinePainter(tester).rows;
    expect(rows.map((r) => r.name), ['Текст 1']);
    expect(rows.single.id, id);

    final items = _previewItems(tester);
    expect(items, hasLength(1));
    expect(items.single.id, id);
    expect(items.single.text, 'EVOLION');
    // Centred in the 1080×1920 frame.
    final centre = items.single.world.apply(Offset.zero);
    expect(centre.dx, closeTo(540, 1e-6));
    expect(centre.dy, closeTo(960, 1e-6));
  });

  testWidgets('tapping a bar selects the layer; properties show its values', (
    tester,
  ) async {
    await _pumpEditor(tester);
    final id = await _addText(tester);
    await tester.tap(find.byTooltip('Снять выделение'));
    await tester.pumpAndSettle();
    expect(_ctl(tester).selectedId, isNull);

    await tester.tapAt(_barPoint(tester, 0, _second ~/ 2));
    await tester.pumpAndSettle();
    expect(_ctl(tester).selectedId, id);

    await _openTool(tester, 'Свойства');
    expect(find.text('540'), findsOneWidget); // position X
    expect(find.text('960'), findsOneWidget); // position Y
    expect(find.text('100%'), findsNWidgets(2)); // scale, opacity
    expect(find.text('0°'), findsOneWidget); // rotation
  });

  testWidgets('slider drag changes the value as ONE undo step', (tester) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    await _openTool(tester, 'Свойства');

    await tester.drag(_slider('Прозрачность'), const Offset(-60, 0));
    await tester.pumpAndSettle();
    final changed = (_layer(p, id)['transform']['opacity']['value'] as num)
        .toDouble();
    expect(changed, lessThan(1));
    expect(find.text('${(changed * 100).round()}%'), findsOneWidget);

    await tester.tap(find.byTooltip('Отменить'));
    await tester.pump();
    expect(find.text('Отменено: изменение «Прозрачность»'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(_layer(p, id)['transform']['opacity']['value'], 1);

    // The step before is adding the layer: the drag was a single step.
    expect(p.undo(), 'добавление текста');
  });

  testWidgets('◆ creates a key; the timeline shows a diamond', (tester) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    await _openTool(tester, 'Свойства');
    expect(
      tester.widget<EvoKeyframeButton>(_diamond('Позиция X')).state,
      EvoKeyState.none,
    );

    await tester.tap(_diamond('Позиция X'));
    await tester.pumpAndSettle();

    final keys = _keys(p, id, 'transform.position');
    expect(keys, hasLength(1));
    expect(keys.single['t'], 0);
    expect(keys.single['v'], [540, 960]);
    expect(
      tester.widget<EvoKeyframeButton>(_diamond('Позиция X')).state,
      EvoKeyState.onKey,
    );
    expect(_timelinePainter(tester).rows.single.keyTimes, [0]);

    // ◆ again removes it.
    await tester.tap(_diamond('Позиция X'));
    await tester.pumpAndSettle();
    expect(_keys(p, id, 'transform.position'), isEmpty);
    expect(_timelinePainter(tester).rows.single.keyTimes, isEmpty);
  });

  testWidgets(
    'changing an animated property at another time adds a second key',
    (tester) async {
      final p = await _pumpEditor(tester);
      final id = await _addText(tester);
      await _openTool(tester, 'Свойства');
      await tester.tap(_diamond('Позиция X'));
      await tester.pumpAndSettle();
      await _closePanel(tester);

      // Scrub one second forward on an empty part of the timeline.
      final (:g, :origin) = _geo(tester);
      await _dragFrom(
        tester,
        origin + Offset(g.centerX, g.rowTop(3) + 10),
        Offset(-g.pps, 0),
      );
      expect(_ctl(tester).playhead, _second);

      await _openTool(tester, 'Свойства');
      expect(
        tester.widget<EvoKeyframeButton>(_diamond('Позиция X')).state,
        EvoKeyState.animated,
      );
      await tester.drag(_slider('Позиция X'), const Offset(40, 0));
      await tester.pumpAndSettle();

      final keys = _keys(p, id, 'transform.position');
      expect(keys, hasLength(2));
      expect(keys[0]['t'], 0);
      expect(keys[0]['v'], [540, 960]);
      expect(keys[1]['t'], _second);
      expect((keys[1]['v'] as List)[0], greaterThan(540));
      expect(_timelinePainter(tester).rows.single.keyTimes, [0, _second]);
    },
  );

  testWidgets('dragging the selected bar moves the layer (one undo step)', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    final g = _geo(tester).g;
    await _dragFrom(
      tester,
      _barPoint(tester, 0, _second ~/ 2),
      Offset(g.pps, 0),
    );
    expect(_layer(p, id)['time']['offset'], _second);
    expect(_timelinePainter(tester).rows.single.start, _second);

    await tester.tap(find.byTooltip('Отменить'));
    await tester.pumpAndSettle();
    expect(_layer(p, id)['time']['offset'], 0);
  });

  testWidgets('dragging bar edges trims the layer', (tester) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);

    // Start edge: +0.5 s.
    var g = _geo(tester).g;
    await _dragFrom(
      tester,
      _barPoint(tester, 0, 0) + const Offset(2, 0),
      Offset(g.pps / 2, 0),
    );
    expect(_layer(p, id)['time']['in'], _second ~/ 2);
    expect(_layer(p, id)['time']['out'], 3 * _second);

    // End edge (zoom out so it is on screen): −1 s.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byTooltip('Уменьшить масштаб'));
      await tester.pumpAndSettle();
    }
    g = _geo(tester).g;
    await _dragFrom(
      tester,
      _barPoint(tester, 0, 3 * _second) - const Offset(2, 0),
      Offset(-g.pps, 0),
    );
    expect(_layer(p, id)['time']['in'], _second ~/ 2);
    expect(_layer(p, id)['time']['out'], 2 * _second);
  });

  testWidgets('interpolation chip changes the key interpolation', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    await _openTool(tester, 'Свойства');
    await tester.tap(_diamond('Прозрачность'));
    await tester.pumpAndSettle();
    await _closePanel(tester);
    await tester.tap(find.byTooltip('Кадр вперёд'));
    await tester.pumpAndSettle();
    await _openTool(tester, 'Свойства');
    await tester.tap(_diamond('Прозрачность'));
    await tester.pumpAndSettle();
    expect(_keys(p, id, 'transform.opacity'), hasLength(2));

    await _openTool(tester, 'Анимация');
    await tester.tap(find.text('Ease out'));
    await tester.pumpAndSettle();
    var k = _keys(p, id, 'transform.opacity').first;
    expect(k['interp'], 'bezier');
    expect(k['ease'], [0.0, 0.0, 0.58, 1.0]);

    await tester.tap(find.text('Hold'));
    await tester.pumpAndSettle();
    k = _keys(p, id, 'transform.opacity').first;
    expect(k['interp'], 'hold');
    expect(k.containsKey('ease'), isFalse);
  });

  testWidgets('dragging on the preview moves the layer', (tester) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    final preview = find.byKey(const ValueKey('preview'));
    await _dragFrom(tester, tester.getCenter(preview), const Offset(60, 0));
    final pos = _layer(p, id)['transform']['position']['value'] as List;
    expect((pos[0] as num).toDouble(), greaterThan(540));
    expect((pos[1] as num).toDouble(), closeTo(960, 1e-6));
  });

  test('newIdsFor maps every id of the layer subtree', () {
    final layer = {
      'id': 'L',
      'parentId': 'P',
      'transform': {
        'opacity': {
          'keys': [
            {'id': 'K1', 't': 0, 'v': 0},
            {'id': 'K2', 't': 1, 'v': 1},
          ],
        },
      },
      'effects': [
        {'id': 'E', 'type': 'x'},
      ],
      'layers': [
        {'id': 'C'},
      ],
    };
    final ids = newIdsFor(layer);
    expect(ids.keys.toSet(), {'L', 'K1', 'K2', 'E', 'C'});
    expect(ids.values.toSet(), hasLength(5));
    for (final v in ids.values) {
      expect(RegExp(r'^[0-7][0-9A-HJKMNP-TV-Z]{25}$').hasMatch(v), isTrue);
    }
  });

  testWidgets(
    'duplicate copies the layer above with new ids; undo removes it',
    (tester) async {
      final p = await _pumpEditor(tester);
      final id = await _addText(tester);
      final c = _ctl(tester);
      c.duplicateSelected();
      await tester.pumpAndSettle();
      expect(c.rows, hasLength(2));
      final copy = c.selectedId!;
      expect(copy, isNot(id));
      expect(c.rows.first.id, copy, reason: 'copy goes above the original');
      expect(_layer(p, copy)['name'], _layer(p, id)['name']);
      c.undo();
      await tester.pumpAndSettle();
      expect(c.rows.map((r) => r.id), [id]);
    },
  );

  testWidgets('split at the playhead cuts the layer in two; undo restores', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    final c = _ctl(tester);
    final out = c.selected!.outPoint;
    c.seek(_second);
    c.splitSelected();
    await tester.pumpAndSettle();
    expect(c.rows, hasLength(2));
    final copy = c.rows.first.id;
    expect(copy, isNot(id));
    expect(c.rows.firstWhere((r) => r.id == id).outPoint, _second);
    expect(c.rows.first.inPoint, _second);
    expect(c.rows.first.outPoint, out);
    expect(_layer(p, copy)['id'], copy);
    c.undo();
    await tester.pumpAndSettle();
    expect(c.rows, hasLength(1));
    expect(c.rows.single.outPoint, out);
  });

  testWidgets('split outside the layer is refused', (tester) async {
    await _pumpEditor(tester);
    await _addText(tester);
    final c = _ctl(tester);
    c.seek(0);
    c.splitSelected();
    await tester.pumpAndSettle();
    expect(c.rows, hasLength(1));
  });

  testWidgets('hide, lock and rename go through layer.update and undo', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    final c = _ctl(tester);
    final name = _layer(p, id)['name'];
    c.setVisible(id, false);
    c.setLocked(id, true);
    c.rename(id, 'Заголовок');
    await tester.pumpAndSettle();
    expect(_layer(p, id)['visible'], false);
    expect(_layer(p, id)['locked'], true);
    expect(_layer(p, id)['name'], 'Заголовок');
    c.seek(_second);
    c.splitSelected();
    await tester.pumpAndSettle();
    expect(c.rows, hasLength(1), reason: 'locked layers refuse split');
    c.undo();
    c.undo();
    c.undo();
    await tester.pumpAndSettle();
    expect(_layer(p, id)['visible'], true);
    expect(_layer(p, id)['locked'] ?? false, false);
    expect(_layer(p, id)['name'], name);
  });

  testWidgets('a drag left open closes when the selection changes', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    final c = _ctl(tester);
    c.beginEdit('drag');
    expect(c.gestureActive, isTrue);
    c.select(null);
    await tester.pumpAndSettle();
    expect(c.gestureActive, isFalse);
    expect(
      c.apply('hide', [
        {
          'op': 'layer.update',
          'layerId': id,
          'set': {'visible': false},
        },
      ]),
      isTrue,
    );
    expect(_layer(p, id)['visible'], false);
  });

  testWidgets('the engine itself refuses to split a locked layer', (
    tester,
  ) async {
    final p = await _pumpEditor(tester);
    final id = await _addText(tester);
    _ctl(tester).setLocked(id, true);
    expect(
      () => p.apply(
        Tx('split', [
          {
            'op': 'layer.split',
            'layerId': id,
            'at': _second,
            'newIds': newIdsFor(_layer(p, id)),
          },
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
  });
}
