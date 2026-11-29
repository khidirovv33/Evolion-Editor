import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  theme: EvoTheme.dark(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('EvoButton: tap, disabled and loading do not fire', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _app(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EvoButton(label: 'Экспорт', onPressed: () => taps++),
            EvoButton(label: 'Выключена', onPressed: null),
            EvoButton(label: 'Идёт', loading: true, onPressed: () => taps++),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Экспорт'));
    await tester.tap(find.text('Выключена'));
    await tester.tap(find.text('Идёт'));
    expect(taps, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('EvoKeyframeButton exposes its state to accessibility', (
    tester,
  ) async {
    for (final s in EvoKeyState.values) {
      await tester.pumpWidget(
        _app(EvoKeyframeButton(state: s, onPressed: () {})),
      );
      expect(
        find.bySemanticsLabel(EvoKeyframeButton.tooltipFor(s)),
        findsOneWidget,
      );
    }
  });

  testWidgets(
    'EvoPropertySlider: animated label turns teal, double tap resets',
    (tester) async {
      double value = 0.3;
      final changes = <String>[];
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, set) => SizedBox(
              width: 360,
              child: EvoPropertySlider(
                label: 'Прозрачность',
                value: value,
                min: 0,
                max: 1,
                defaultValue: 1,
                keyState: EvoKeyState.animated,
                onKeyPressed: () {},
                onChangeStart: (_) => changes.add('start'),
                onChangeEnd: (_) => changes.add('end'),
                onChanged: (v) => set(() => value = v),
              ),
            ),
          ),
        ),
      );
      final label = tester.widget<Text>(find.text('Прозрачность'));
      expect(label.style?.color, EvoColors.accentActive);

      // A single tap on the label does nothing.
      await tester.tap(find.text('Прозрачность'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(value, 0.3);

      // Double tap on the label (or the value) resets to the default.
      final labelFinder = find.text('Прозрачность');
      await tester.tap(labelFinder);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(labelFinder);
      await tester.pumpAndSettle();
      expect(value, 1.0);
      expect(changes, ['start', 'end']);
    },
  );

  testWidgets('EvoSegmented reports the tapped item', (tester) async {
    var selected = 'wheels';
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, set) => SizedBox(
            width: 360,
            child: EvoSegmented<String>(
              items: const [
                ('basic', 'Базовая'),
                ('curves', 'Кривые'),
                ('wheels', 'Колёса'),
                ('hsl', 'HSL'),
                ('lut', 'LUT'),
              ],
              value: selected,
              onChanged: (v) => set(() => selected = v),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('HSL'));
    await tester.pumpAndSettle();
    expect(selected, 'hsl');
  });

  testWidgets('EvoBottomTabs: selection and badge in semantics', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, set) => EvoBottomTabs(
            items: const [
              EvoTabItem(icon: Icons.content_cut, label: 'Монтаж'),
              EvoTabItem(icon: Icons.gesture, label: 'Моушн'),
              EvoTabItem(
                icon: Icons.palette_outlined,
                label: 'Цвет',
                badge: 'P2',
              ),
            ],
            selected: selected,
            onSelected: (i) => set(() => selected = i),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Моушн'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.bySemanticsLabel('Цвет, P2'), findsOneWidget);
  });

  testWidgets('components meet tap-target and text-contrast guidelines', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: Column(
            children: [
              EvoButton(label: 'Экспорт', onPressed: () {}),
              EvoButton(
                label: 'Отмена',
                variant: EvoButtonVariant.secondary,
                onPressed: () {},
              ),
              EvoButton(
                label: 'Удалить',
                variant: EvoButtonVariant.danger,
                onPressed: () {},
              ),
              EvoIconButton(
                icon: Icons.undo,
                tooltip: 'Отменить',
                onPressed: () {},
              ),
              EvoKeyframeButton(state: EvoKeyState.onKey, onPressed: () {}),
              EvoChip(label: '9:16', selected: true, onTap: () {}),
              EvoChip(label: '16:9', selected: false, onTap: () {}),
              const EvoBadge('Скоро'),
            ],
          ),
        ),
      ),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
