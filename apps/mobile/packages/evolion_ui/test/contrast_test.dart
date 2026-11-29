// Enforces WCAG 2.1 contrast for token pairs (DESIGN_SYSTEM.md §Accessibility).
import 'dart:math' as math;

import 'package:evolion_ui/evolion_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _channel(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

double contrast(Color a, Color b) {
  final x = _luminance(a), y = _luminance(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  const backgrounds = {
    'background': EvoColors.background,
    'surface': EvoColors.surface,
    'surfaceRaised': EvoColors.surfaceRaised,
  };

  // Normal text: >= 4.5:1 on every surface it can appear on.
  const text = {
    'textPrimary': EvoColors.textPrimary,
    'textSecondary': EvoColors.textSecondary,
    'textTertiary': EvoColors.textTertiary,
    'accent': EvoColors.accent,
    'accentActive': EvoColors.accentActive,
    'danger': EvoColors.danger,
    'warning': EvoColors.warning,
    'success': EvoColors.success,
    'violet': EvoColors.violet,
  };

  for (final MapEntry(key: bn, value: bg) in backgrounds.entries) {
    for (final MapEntry(key: tn, value: fg) in text.entries) {
      test('$tn on $bn >= 4.5:1', () {
        expect(
          contrast(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$tn on $bn',
        );
      });
    }
    test('borderStrong on $bn >= 3:1 (interactive boundaries)', () {
      expect(contrast(EvoColors.borderStrong, bg), greaterThanOrEqualTo(3.0));
    });
  }

  test('text on accent fills uses onAccent (>= 4.5:1)', () {
    expect(
      contrast(EvoColors.onAccent, EvoColors.accentActive),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      contrast(EvoColors.onAccent, EvoColors.accent),
      greaterThanOrEqualTo(4.5),
    );
    for (final c in EvoColors.ctaGradient.colors) {
      expect(contrast(EvoColors.onAccent, c), greaterThanOrEqualTo(4.5));
    }
    expect(
      contrast(EvoColors.graphite, EvoColors.danger),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('white on teal is not allowed (documented reason for onAccent)', () {
    expect(contrast(const Color(0xFFFFFFFF), EvoColors.accent), lessThan(3));
  });
}
