import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

enum EvoButtonVariant {
  /// Filled bright teal, graphite text. One per screen: the main action.
  primary,

  /// Outlined, for secondary actions next to a primary one.
  secondary,

  /// Text only, for low-emphasis actions.
  ghost,

  /// Destructive confirmation (delete project).
  danger,
}

enum EvoButtonSize { medium, small }

/// Evolion button. Disabled when [onPressed] is null; shows a spinner and
/// ignores taps while [loading].
class EvoButton extends StatelessWidget {
  const EvoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = EvoButtonVariant.primary,
    this.size = EvoButtonSize.medium,
    this.loading = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final EvoButtonVariant variant;
  final EvoButtonSize size;
  final bool loading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (bg, fg, border) = switch (variant) {
      EvoButtonVariant.primary => (
        EvoColors.accentActive,
        EvoColors.onAccent,
        null,
      ),
      EvoButtonVariant.secondary => (
        Colors.transparent,
        EvoColors.textPrimary,
        EvoColors.borderStrong,
      ),
      EvoButtonVariant.ghost => (Colors.transparent, EvoColors.accent, null),
      EvoButtonVariant.danger => (EvoColors.danger, EvoColors.graphite, null),
    };
    final height = size == EvoButtonSize.medium
        ? EvoSize.buttonM
        : EvoSize.buttonS;
    final iconSize = size == EvoButtonSize.medium ? EvoSize.iconS : 16.0;

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox.square(
            dimension: iconSize,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: iconSize, color: fg),
        if (loading || icon != null) const SizedBox(width: EvoSpace.s),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                (size == EvoButtonSize.medium
                        ? EvoType.bodyStrong
                        : EvoType.label.copyWith(fontWeight: FontWeight.w600))
                    .copyWith(color: fg),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: EvoMotion.fast,
        opacity: enabled || loading ? 1 : 0.38,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(EvoRadius.s),
            side: border == null ? BorderSide.none : BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: height, minWidth: height),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: size == EvoButtonSize.medium
                      ? EvoSpace.l
                      : EvoSpace.m,
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Square icon button with an optional "active" state (teal), used in the top
/// bar, transport and timeline toolbar. Always has a tooltip for accessibility.
class EvoIconButton extends StatelessWidget {
  const EvoIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.size = EvoSize.iconM,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null
        ? EvoColors.textDisabled
        : active
        ? EvoColors.accentActive
        : EvoColors.textPrimary;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: active,
        enabled: onPressed != null,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onPressed,
          radius: EvoSize.minTouch / 2,
          child: SizedBox.square(
            dimension: EvoSize.minTouch,
            child: Center(
              child: AnimatedSwitcher(
                duration: EvoMotion.fast,
                child: Icon(
                  icon,
                  key: ValueKey(color),
                  size: size,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
