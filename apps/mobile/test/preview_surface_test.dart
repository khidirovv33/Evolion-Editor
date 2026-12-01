import 'dart:async';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion/app/bootstrap.dart';
import 'package:evolion/app/engine_scope.dart';
import 'package:evolion/features/editor/editor_controller.dart';
import 'package:evolion/features/editor/editor_screen.dart';
import 'package:evolion/features/editor/preview_view.dart';
import 'package:evolion/l10n/app_localizations.dart';
import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/preview_doubles.dart';

Future<PreviewEngine> _pumpEditor(
  WidgetTester tester, {
  PreviewEngine? engine,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final e = engine ?? PreviewEngine();
  final project = e.createProject(
    const ProjectSettings(name: 'Тест', width: 1080, height: 1920),
  );
  await tester.pumpWidget(
    EngineScope(
      engine: e,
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
  if (settle) await tester.pumpAndSettle();
  return e;
}

EditorController _ctl(WidgetTester tester) =>
    tester.state<EditorScreenState>(find.byType(EditorScreen)).controller;

Finder get _preview => find.byKey(const ValueKey('preview'));
Finder get _texture => find.byKey(const ValueKey('preview-texture'));

PreviewPainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(of: _preview, matching: find.byType(CustomPaint)),
            )
            .painter!
        as PreviewPainter;

void main() {
  testWidgets('the engine preview is shown as a Texture in the frame', (
    tester,
  ) async {
    final e = await _pumpEditor(tester);
    expect(e.creates, hasLength(1));
    final s = e.surfaces.single;
    expect(tester.widget<Texture>(_texture).textureId, s.textureId);

    // Buffer = the composition rectangle in physical pixels, same aspect,
    // never above the composition size.
    final rect = tester.getSize(_texture);
    expect(s.width, closeTo(rect.width * 1.5, 1));
    expect(s.height, closeTo(rect.height * 1.5, 1));
    expect(s.width, lessThanOrEqualTo(1080));
    expect(s.height / s.width, closeTo(1920 / 1080, 0.01));
    expect(_painter(tester).overlayOnly, isTrue);
    expect(s.shown, [0]);
  });

  testWidgets('show(t) follows seek, step and playback', (tester) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    final c = _ctl(tester);

    c.seek(ticksPerSecond);
    await tester.pump();
    expect(s.shown.last, ticksPerSecond);

    c.stepFrames(1);
    await tester.pump();
    expect(s.shown.last, ticksPerSecond + c.frameTicks);

    c.stepFrames(-2);
    await tester.pump();
    expect(s.shown.last, ticksPerSecond - c.frameTicks);

    final before = s.shown.length;
    c.setPlaying(true);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    c.setPlaying(false);
    await tester.pump();
    expect(s.shown.length, greaterThan(before + 3));
    expect(s.shown.last, c.playhead);
    expect(s.shown.last, greaterThan(ticksPerSecond));
  });

  testWidgets('scrubbing the timeline shows each new time', (tester) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    final timeline = find.byKey(const ValueKey('timeline'));
    final top = tester.getTopLeft(timeline);
    // Scrub: drag the timeline to the left moves the playhead forward.
    final gesture = await tester.startGesture(top + const Offset(330, 8));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_ctl(tester).playhead, greaterThan(0));
    expect(s.shown.last, _ctl(tester).playhead);
  });

  testWidgets('a layout change resizes the one surface', (tester) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    final before = (s.width, s.height);

    tester.view.physicalSize = const Size(1080, 1500);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(1080, 1300);
    await tester.pumpAndSettle();

    expect(e.creates, hasLength(1), reason: 'never a second surface');
    expect(s.resizes, isNotEmpty);
    expect((s.width, s.height), isNot(before));
    final rect = tester.getSize(_texture);
    expect(s.height, closeTo(rect.height * 1.5, 1));
    expect(s.disposed, isFalse);
  });

  testWidgets('a tap selects the layer the engine hit test reports', (
    tester,
  ) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    final c = _ctl(tester);
    c.addText();
    await tester.pumpAndSettle();
    final id = c.selectedId!;
    c.select(null);
    await tester.pumpAndSettle();

    s.hitResult = id;
    await tester.tapAt(tester.getCenter(_texture));
    await tester.pumpAndSettle();
    expect(c.selectedId, id);
    // The centre of the frame is the centre of the buffer.
    expect(s.hits.last.$1, closeTo(s.width / 2, 1));
    expect(s.hits.last.$2, closeTo(s.height / 2, 1));

    s.hitResult = null;
    await tester.tapAt(tester.getTopLeft(_texture) + const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(c.selectedId, isNull);
    expect(s.hits.last.$1, closeTo(6, 1)); // dpr 3 × preview scale 0.5
  });

  testWidgets('with a texture only the selected layer gets an outline', (
    tester,
  ) async {
    await _pumpEditor(tester);
    final c = _ctl(tester);
    c.addText();
    c.addShape('rect');
    await tester.pumpAndSettle();
    final p = _painter(tester);
    expect(p.overlayOnly, isTrue);
    expect(p.items, hasLength(2));
    expect(p.selectedId, c.selectedId);
  });

  testWidgets('dragging over the texture still moves the selected layer', (
    tester,
  ) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    final c = _ctl(tester);
    c.addText();
    await tester.pumpAndSettle();
    final id = c.selectedId!;
    s.hitResult = id;
    final gesture = await tester.startGesture(tester.getCenter(_texture));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(8, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    final pos = c.evaluated[id]!.position;
    expect(pos[0], greaterThan(540));
    expect(pos[1], closeTo(960, 1e-6));
  });

  testWidgets('closing the editor disposes the surface', (tester) async {
    final e = await _pumpEditor(tester);
    final s = e.surfaces.single;
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(s.disposed, isTrue);
  });

  testWidgets('a surface that arrives after the editor closed is disposed', (
    tester,
  ) async {
    final gate = Completer<PreviewSurface?>();
    final e = PreviewEngine()..gate = gate;
    await _pumpEditor(tester, engine: e, settle: false);
    await tester.pump();
    expect(e.creates, hasLength(1));
    await tester.pumpWidget(const SizedBox());

    final late = FakePreviewSurface(10, 10);
    gate.complete(late);
    await tester.pump();
    expect(late.disposed, isTrue);
    expect(late.shown, isEmpty);
  });

  testWidgets('no preview support: wireframe, asked only once', (tester) async {
    final e = await _pumpEditor(
      tester,
      engine: PreviewEngine(supported: false),
    );
    expect(_texture, findsNothing);
    expect(_painter(tester).overlayOnly, isFalse);
    tester.view.physicalSize = const Size(1080, 1500);
    await tester.pumpAndSettle();
    expect(e.creates, hasLength(1));
  });

  group('bundled fonts', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('Inter is registered with the engine', () async {
      final e = PreviewEngine();
      await registerBundledFonts(e);
      expect(e.fonts, hasLength(1));
      final (family, weight, italic, size) = e.fonts.single;
      expect((family, weight, italic), ('Inter', 400, false));
      expect(size, greaterThan(100000));
    });

    test('a missing font is logged, not fatal', () async {
      final e = PreviewEngine();
      await registerBundledFonts(e, bundle: _EmptyBundle());
      expect(e.fonts, isEmpty);
    });
  });
}

class _EmptyBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) =>
      Future.error(FlutterError('no asset $key'));
}
