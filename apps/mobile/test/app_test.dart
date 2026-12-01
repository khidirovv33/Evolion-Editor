import 'package:engine_bridge/engine_bridge.dart';
import 'package:evolion/app/app.dart';
import 'package:evolion/features/editor/timeline_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  AppSettings? settings,
  bool real = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    EvolionApp(engine: FakeEngine(), realEngine: real, settings: settings),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home: empty state and demo banner', (tester) async {
    await _pumpApp(
      tester,
      settings: AppSettings()..locale = const Locale('ru'),
    );
    expect(find.text('Создайте первый проект'), findsOneWidget);
    expect(find.textContaining('Демо-режим'), findsOneWidget);
    expect(find.text('Новый проект'), findsOneWidget);
  });

  testWidgets('create project → editor → add text → undo → back to the list', (
    tester,
  ) async {
    await _pumpApp(
      tester,
      settings: AppSettings()..locale = const Locale('ru'),
    );

    await tester.tap(find.text('Новый проект'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('16:9'));
    await tester.pump();
    expect(find.text('1920 × 1080'), findsOneWidget);
    await tester.tap(find.text('Создать'));
    await tester.pumpAndSettle();

    // Editor opened with the default name and no layers.
    expect(find.text('Проект 1'), findsOneWidget);
    expect(find.text('Пока нет слоёв. Нажмите «Добавить».'), findsOneWidget);

    List<String> layerNames() => [
      for (final r
          in (tester
                      .widget<CustomPaint>(
                        find.descendant(
                          of: find.byKey(const ValueKey('timeline')),
                          matching: find.byType(CustomPaint),
                        ),
                      )
                      .painter!
                  as TimelinePainter)
              .rows)
        r.name,
    ];

    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Текст'));
    await tester.pumpAndSettle();
    expect(layerNames(), ['Текст 1']);

    await tester.tap(find.byTooltip('Отменить'));
    await tester.pump();
    expect(find.text('Отменено: добавление текста'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(layerNames(), isEmpty);

    await tester.tap(find.byTooltip('Повторить'));
    await tester.pumpAndSettle();
    expect(layerNames(), ['Текст 1']);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Проект 1'), findsOneWidget);
    expect(find.textContaining('1080p · 30 fps'), findsOneWidget);
  });

  testWidgets('settings: switching to English updates the UI', (tester) async {
    final settings = AppSettings()..locale = const Locale('ru');
    await _pumpApp(tester, settings: settings);
    await tester.tap(find.byTooltip('Настройки'));
    await tester.pumpAndSettle();
    expect(find.text('Ядро: демо (в памяти)'), findsOneWidget);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Engine: demo (in memory)'), findsOneWidget);
  });
}
