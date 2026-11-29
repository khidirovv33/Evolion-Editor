import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Small label: "Скоро", "P2", "Новое".
class EvoBadge extends StatelessWidget {
  const EvoBadge(this.text, {super.key, this.color = EvoColors.accentActive});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: EvoSpace.s, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(EvoRadius.xs),
    ),
    child: Text(
      text,
      style: EvoType.micro.copyWith(color: color, fontWeight: FontWeight.w600),
    ),
  );
}

/// Large home action card ("Новый проект" primary, "AI Studio" secondary).
class EvoActionCard extends StatelessWidget {
  const EvoActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.primary = false,
    this.badge,
  });

  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool primary;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? EvoColors.onAccent : EvoColors.textPrimary;
    return Semantics(
      button: true,
      label: badge == null ? title : '$title, $badge',
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(EvoRadius.l),
          child: Ink(
            decoration: BoxDecoration(
              gradient: primary
                  ? EvoColors.ctaGradient
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1D3A3D), Color(0xFF15282B)],
                    ),
              borderRadius: BorderRadius.circular(EvoRadius.l),
              border: Border.all(
                color: primary ? EvoColors.accent : EvoColors.borderSubtle,
              ),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: primary
                              ? EvoColors.onAccent.withValues(alpha: 0.12)
                              : Colors.transparent,
                        ),
                        child: Icon(
                          icon,
                          size: 30,
                          color: primary
                              ? EvoColors.onAccent
                              : EvoColors.accentActive,
                        ),
                      ),
                      const SizedBox(height: EvoSpace.m),
                      Text(title, style: EvoType.heading.copyWith(color: fg)),
                    ],
                  ),
                ),
                if (badge != null)
                  Positioned(
                    top: EvoSpace.s,
                    right: EvoSpace.s,
                    child: EvoBadge(badge!),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small square tile (Импорт, Пресеты, Шрифты; "Добавить слой" grid).
class EvoTile extends StatelessWidget {
  const EvoTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: EvoColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(EvoRadius.m),
          side: const BorderSide(color: EvoColors.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: iconColor ?? EvoColors.textPrimary),
                const SizedBox(height: EvoSpace.s - 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EvoType.caption.copyWith(color: EvoColors.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Panel with a header (title, optional back, confirm ✓) used for editor
/// tool panels over the timeline and for bottom sheets.
class EvoPanel extends StatelessWidget {
  const EvoPanel({
    super.key,
    required this.title,
    required this.child,
    this.onBack,
    this.onDone,
    this.actions = const [],
  });

  final String title;
  final Widget child;
  final VoidCallback? onBack;
  final VoidCallback? onDone;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: EvoColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(EvoRadius.l)),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 16)],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    tooltip: 'Назад',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: onBack,
                  )
                else
                  const SizedBox(width: EvoSpace.l),
                Expanded(
                  child: Text(
                    title,
                    style: EvoType.heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ...actions,
                if (onDone != null)
                  IconButton(
                    tooltip: 'Готово',
                    icon: const Icon(
                      Icons.check,
                      color: EvoColors.accentActive,
                    ),
                    onPressed: onDone,
                  ),
              ],
            ),
          ),
          const Divider(),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// List row (project list, settings).
class EvoListRow extends StatelessWidget {
  const EvoListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
  });
  final String title;
  final String? subtitle;
  final Widget? leading, trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: EvoColors.surface,
      borderRadius: BorderRadius.circular(EvoRadius.l),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(EvoSpace.s + 2),
          child: Row(
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: EvoSpace.m + 2),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: EvoType.heading,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: EvoSpace.xs),
                      Text(
                        subtitle!,
                        style: EvoType.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}
