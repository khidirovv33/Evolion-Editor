// Checks that the bundled variable Inter really renders different weights.
import 'dart:io';

import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _width(TextStyle style) {
  final tp = TextPainter(
    text: TextSpan(text: 'EVOLION · Прозрачность 00:00:12:18', style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  return tp.width;
}

void main() {
  setUpAll(() async {
    final bytes = File('fonts/Inter-Variable.ttf').readAsBytesSync();
    final loader = FontLoader('packages/evolion_ui/Inter')
      ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
    await loader.load();
  });

  test('variable weight changes glyph widths (bold is wider)', () {
    final regular = _width(EvoType.body);
    final bold = _width(EvoType.bodyStrong);
    expect(
      bold,
      greaterThan(regular * 1.02),
      reason: 'regular=$regular bold=$bold',
    );
  });

  test('weights applied through copyWith(fontWeight) also take effect', () {
    final regular = _width(EvoType.label);
    final bold = _width(EvoType.label.copyWith(fontWeight: FontWeight.w700));
    expect(
      bold,
      greaterThan(regular * 1.02),
      reason: 'regular=$regular bold=$bold',
    );
  });

  test('tabular figures: every digit has the same advance', () {
    final digits = [
      for (var d = 0; d <= 9; d++)
        TextPainter(
          text: TextSpan(text: '$d$d$d$d', style: EvoType.numeric),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    expect(digits.map((p) => p.width.toStringAsFixed(2)).toSet().length, 1);
  });
}
