import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Animation state of a property at the playhead (USER_FLOWS S2).
enum EvoKeyState {
  /// Static value: editing changes the value everywhere.
  none,

  /// Animated, but no key at the playhead: editing adds a key.
  animated,

  /// A key sits exactly at the playhead: editing changes that key.
  onKey,
}

/// The ◆ button next to every animatable property.
/// grey outline = static · teal outline = animated · teal fill = key here.
class EvoKeyframeButton extends StatelessWidget {
  const EvoKeyframeButton({
    super.key,
    required this.state,
    required this.onPressed,
  });

  final EvoKeyState state;
  final VoidCallback? onPressed;

  static String tooltipFor(EvoKeyState s) => switch (s) {
    EvoKeyState.none => 'Анимировать свойство',
    EvoKeyState.animated => 'Добавить keyframe',
    EvoKeyState.onKey => 'Удалить keyframe',
  };

  @override
  Widget build(BuildContext context) {
    final color = state == EvoKeyState.none
        ? EvoColors.textSecondary
        : EvoColors.accentActive;
    return Tooltip(
      message: tooltipFor(state),
      child: Semantics(
        button: true,
        label: tooltipFor(state),
        toggled: state == EvoKeyState.onKey,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: EvoSize.minTouch / 2,
          child: SizedBox.square(
            dimension: EvoSize.minTouch,
            child: Center(
              child: Transform.rotate(
                angle: math.pi / 4,
                child: AnimatedContainer(
                  duration: EvoMotion.fast,
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: state == EvoKeyState.onKey
                        ? EvoColors.accentActive
                        : Colors.transparent,
                    border: Border.all(color: color, width: 2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A property row: label · slider · value · ◆ (Свойства panel, Color panel).
///
/// * Gradient tracks for colour properties ([trackGradient]).
/// * Double-tap resets to [defaultValue].
/// * The label turns teal when the property is animated.
/// * [onChangeStart] / [onChangeEnd] bracket one undo step.
class EvoPropertySlider extends StatelessWidget {
  const EvoPropertySlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.defaultValue,
    this.format,
    this.keyState,
    this.onKeyPressed,
    this.onChangeStart,
    this.onChangeEnd,
    this.trackGradient,
    this.enabled = true,
  });

  final String label;
  final double value, min, max;
  final double? defaultValue;
  final ValueChanged<double> onChanged;
  final String Function(double)? format;
  final EvoKeyState? keyState;
  final VoidCallback? onKeyPressed;
  final ValueChanged<double>? onChangeStart, onChangeEnd;
  final List<Color>? trackGradient;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final animated = keyState != null && keyState != EvoKeyState.none;
    final v = value.clamp(min, max);
    final text = format?.call(value) ?? value.toStringAsFixed(1);

    Widget slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: trackGradient == null ? 3 : 4,
        activeTrackColor: trackGradient == null
            ? EvoColors.accent
            : Colors.transparent,
        inactiveTrackColor: trackGradient == null
            ? EvoColors.borderSubtle
            : Colors.transparent,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      ),
      child: Slider(
        value: v,
        min: min,
        max: max,
        onChangeStart: enabled ? onChangeStart : null,
        onChangeEnd: enabled ? onChangeEnd : null,
        onChanged: enabled ? onChanged : null,
      ),
    );
    if (trackGradient != null) {
      slider = Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            left: 24,
            right: 24,
            child: Center(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: trackGradient!),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          slider,
        ],
      );
    }

    // Reset lives on the label and value, not on the track: the slider's own
    // tap recognizer would win the gesture arena and move the thumb instead.
    final VoidCallback? reset = enabled && defaultValue != null
        ? () {
            HapticFeedback.selectionClick();
            onChangeStart?.call(value);
            onChanged(defaultValue!);
            onChangeEnd?.call(defaultValue!);
          }
        : null;

    return Semantics(
      label: label,
      value: text,
      onLongPressHint: reset == null ? null : 'Сбросить',
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: reset,
              child: SizedBox(
                width: 104,
                height: 48,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EvoType.label.copyWith(
                      color: !enabled
                          ? EvoColors.textDisabled
                          : animated
                          ? EvoColors.accentActive
                          : EvoColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: slider),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: reset,
              child: SizedBox(
                width: 56,
                height: 48,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(text, style: EvoType.numeric),
                ),
              ),
            ),
            if (keyState != null)
              EvoKeyframeButton(
                state: keyState!,
                onPressed: enabled ? onKeyPressed : null,
              )
            else
              const SizedBox(width: EvoSpace.l),
          ],
        ),
      ),
    );
  }
}
