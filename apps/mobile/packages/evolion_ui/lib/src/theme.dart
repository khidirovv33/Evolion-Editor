import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Material theme configured from Evolion tokens, so stock widgets (dialogs,
/// snack bars, text selection, scroll bars) match the design system.
abstract final class EvoTheme {
  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      // Stock Material widgets (dialogs, snack bars, menus) use Inter too.
      fontFamily: 'packages/${EvoType.package}/${EvoType.family}',
      colorScheme: const ColorScheme.dark(
        primary: EvoColors.accentActive,
        onPrimary: EvoColors.onAccent,
        secondary: EvoColors.accent,
        onSecondary: EvoColors.onAccent,
        surface: EvoColors.surface,
        onSurface: EvoColors.textPrimary,
        error: EvoColors.danger,
        onError: EvoColors.graphite,
        outline: EvoColors.borderStrong,
        outlineVariant: EvoColors.borderSubtle,
      ),
      scaffoldBackgroundColor: EvoColors.background,
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(
        bodyColor: EvoColors.textPrimary,
        displayColor: EvoColors.textPrimary,
      ),
      iconTheme: const IconThemeData(
        color: EvoColors.textPrimary,
        size: EvoSize.iconM,
      ),
      dividerTheme: const DividerThemeData(
        color: EvoColors.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: EvoColors.accentActive,
        selectionColor: EvoColors.accent.withValues(alpha: 0.35),
        selectionHandleColor: EvoColors.accentActive,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: EvoColors.surfaceOverlay,
        contentTextStyle: EvoType.body,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(EvoRadius.s),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: EvoColors.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(EvoRadius.l),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: EvoColors.surface,
        showDragHandle: true,
        dragHandleColor: EvoColors.borderStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(EvoRadius.xl),
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: EvoColors.surfaceOverlay,
          borderRadius: BorderRadius.circular(EvoRadius.xs),
        ),
        textStyle: EvoType.caption.copyWith(color: EvoColors.textPrimary),
      ),
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        activeTrackColor: EvoColors.accent,
        inactiveTrackColor: EvoColors.borderSubtle,
        thumbColor: EvoColors.textPrimary,
        overlayColor: Color(0x3355C7B5),
      ),
    );
  }
}
