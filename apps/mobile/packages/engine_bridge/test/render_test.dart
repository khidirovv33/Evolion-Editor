// Rendering through FFI (ADR-0008): renderFrame, registerFont, createPreview.
// The FfiEngine part runs when EVO_ENGINE_LIB points to the native library
// (see engine_contract_test.dart); skipped otherwise.
import 'dart:io';
import 'dart:typed_data';

import 'package:engine_bridge/engine_bridge.dart';
import 'package:flutter_test/flutter_test.dart';

final String? _nativeLib = Platform.environment['EVO_ENGINE_LIB'];

/// Bundled Inter (apps/mobile/packages/evolion_ui), relative to this package.
const _interPath = '../evolion_ui/fonts/Inter-Variable.ttf';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FakeEngine', () {
    test('has no renderer and no preview', () async {
      final engine = FakeEngine();
      final project = engine.createProject(const ProjectSettings(name: 'R'));
      expect(project.renderFrame(0, 8, 8), isNull);
      expect(await project.createPreview(8, 8), isNull);
      project.close();
      engine.dispose();
    });
  });

  final nativeLib = _nativeLib;
  if (nativeLib == null || !File(nativeLib).existsSync()) {
    test(
      'FfiEngine render (skipped: set EVO_ENGINE_LIB to the native library)',
      () {},
      skip: true,
    );
    return;
  }

  group('FfiEngine', () {
    late Directory root;
    late FfiEngine engine;
    late EvoProject project;

    setUp(() {
      root = Directory.systemTemp.createTempSync('evolion_render_');
      engine = FfiEngine.open(projectsDir: root.path, libraryPath: nativeLib);
      project = engine.createProject(const ProjectSettings(name: 'Render'));
    });

    tearDown(() {
      project.close();
      engine.dispose();
      root.deleteSync(recursive: true);
    });

    test('renderFrame returns packed RGBA with the background', () {
      // 54×96 keeps the 1080×1920 aspect: no letterbox.
      final px = project.renderFrame(0, 54, 96)!;
      expect(px.length, 54 * 96 * 4);
      // Default background: opaque black.
      expect(px.sublist(0, 4), [0, 0, 0, 255]);
      final last = px.length - 4;
      expect(px.sublist(last, last + 4), [0, 0, 0, 255]);
    });

    test('renderFrame rejects bad sizes', () {
      expect(
        () => project.renderFrame(0, 0, 10),
        throwsA(isA<EngineException>()),
      );
    });

    test('registerFont accepts Inter and rejects garbage', () {
      final bytes = File(_interPath).readAsBytesSync();
      engine.registerFont('Inter', 400, false, bytes);
      engine.registerFont('Inter', 700, false, bytes);
      expect(
        () => engine.registerFont(
          'Junk',
          400,
          false,
          Uint8List.fromList([1, 2, 3]),
        ),
        throwsA(
          isA<EngineException>().having(
            (e) => e.status,
            'status',
            EvoStatus.invalidArgument,
          ),
        ),
      );
    });

    test('createPreview is null on the host', () async {
      expect(await project.createPreview(540, 960), isNull);
    });
  });
}
