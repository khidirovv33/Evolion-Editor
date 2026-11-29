import 'package:material_ui/material_ui.dart';

import '../tokens.dart';

/// Selectable chip (interpolation presets, aspect ratios, fps).
class EvoChip extends StatelessWidget {
  const EvoChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = onTap == null
        ? EvoColors.textDisabled
        : selected
        ? EvoColors.accentActive
        : EvoColors.textPrimary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? EvoColors.accentSoft : EvoColors.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(EvoRadius.s),
          side: BorderSide(
            color: selected ? EvoColors.accent : EvoColors.borderSubtle,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: EvoSize.buttonS),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: EvoSpace.m),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: EvoSpace.xs),
                  ],
                  Text(
                    label,
                    style: EvoType.label.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Segmented tabs with a sliding pill (Цвет: Базовая / Кривые / Колёса / HSL / LUT).
class EvoSegmented<T> extends StatelessWidget {
  const EvoSegmented({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });

  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final index = items.indexWhere((e) => e.$1 == value);
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 8) / items.length;
        return Container(
          height: 44,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: EvoColors.surfaceRaised,
            borderRadius: BorderRadius.circular(EvoRadius.m),
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: EvoMotion.normal,
                curve: EvoMotion.standard,
                left: w * (index < 0 ? 0 : index),
                top: 0,
                bottom: 0,
                width: w,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: EvoColors.accentSoft,
                    border: Border.all(color: EvoColors.accent),
                    borderRadius: BorderRadius.circular(EvoRadius.s),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final (v, label) in items)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: v == value,
                        label: label,
                        excludeSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(EvoRadius.s),
                          onTap: () => onChanged(v),
                          child: Center(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: EvoType.label.copyWith(
                                color: v == value
                                    ? EvoColors.accentActive
                                    : EvoColors.textSecondary,
                                fontWeight: v == value
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class EvoTabItem {
  const EvoTabItem({
    required this.icon,
    required this.label,
    this.enabled = true,
    this.badge,
  });
  final IconData icon;
  final String label;
  final bool enabled;

  /// Short badge such as "P2" or "Скоро" for features not yet available.
  final String? badge;
}

/// Bottom section bar of the editor (Монтаж, Моушн, Цвет, Эффекты, Аудио, AI Studio)
/// and tool strips. Scrolls horizontally when items do not fit.
class EvoBottomTabs extends StatelessWidget {
  const EvoBottomTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
  });

  final List<EvoTabItem> items;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: EvoSize.bottomBar,
      decoration: const BoxDecoration(
        color: EvoColors.background,
        border: Border(top: BorderSide(color: EvoColors.borderSubtle)),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          const minItem = 68.0;
          final fits = c.maxWidth / items.length >= minItem;
          final width = fits ? c.maxWidth / items.length : minItem;
          return ListView.builder(
            scrollDirection: Axis.horizontal,
            physics: fits ? const NeverScrollableScrollPhysics() : null,
            itemCount: items.length,
            itemBuilder: (context, i) => SizedBox(width: width, child: _tab(i)),
          );
        },
      ),
    );
  }

  Widget _tab(int i) {
    final item = items[i];
    final active = i == selected;
    final color = !item.enabled
        ? EvoColors.textDisabled
        : active
        ? EvoColors.accentActive
        : EvoColors.textPrimary;
    return Semantics(
      button: true,
      selected: active,
      enabled: item.enabled,
      label: item.badge == null ? item.label : '${item.label}, ${item.badge}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelected(i),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(item.icon, color: color, size: EvoSize.iconM),
                if (item.badge != null)
                  Positioned(
                    right: -22,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: EvoColors.surfaceOverlay,
                        borderRadius: BorderRadius.circular(EvoRadius.xs),
                      ),
                      child: Text(
                        item.badge!,
                        style: EvoType.micro.copyWith(fontSize: 9),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: EvoSpace.xs),
            Text(
              item.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EvoType.micro.copyWith(color: color),
            ),
            const SizedBox(height: EvoSpace.xs),
            AnimatedContainer(
              duration: EvoMotion.normal,
              curve: EvoMotion.standard,
              width: active ? 24 : 0,
              height: 3,
              decoration: BoxDecoration(
                color: EvoColors.accentActive,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
