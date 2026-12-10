import 'dart:ui';

import 'package:flutter/material.dart';

import '../app/theme.dart';

class NavDestinationData {
  final IconData icon;
  final String label;
  const NavDestinationData(this.icon, this.label);
}

/// סרגל תחתון צף בצורת קפסולה, זכוכית עדינה, סימון בחירה בקפסולה פנימית - סעיף 3.1.
class FloatingCapsuleNav extends StatelessWidget {
  final List<NavDestinationData> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final bool compact;

  const FloatingCapsuleNav({
    super.key,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
    this.compact = false,
  });

  /// גובה הסרגל עצמו (ללא safe area ושוליים).
  static double heightFor(BuildContext context, {required bool compact}) {
    final scaler = MediaQuery.textScalerOf(context);
    final label = compact ? 0.0 : scaler.scale(12) * 1.3 + 2;
    return (compact ? 56.0 : 52.0 + label).clamp(56.0, 120.0);
  }

  static const double outerMargin = 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mq = MediaQuery.of(context);
    final reduceTransparency = mq.highContrast;
    final h = heightFor(context, compact: compact);
    final bg = scheme.surfaceContainer.withValues(
      alpha: reduceTransparency ? 1 : 0.78,
    );

    Widget bar = Container(
      height: h,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(h / 2),
        border: Border.all(
          color: scheme.outline.withValues(
            alpha: reduceTransparency ? 0.9 : 0.18,
          ),
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(
              child: _NavItem(
                data: destinations[i],
                selected: i == selectedIndex,
                compact: compact,
                onTap: () => onSelected(i),
                index: i,
                count: destinations.length,
              ),
            ),
        ],
      ),
    );

    if (!reduceTransparency) {
      bar = ClipRRect(
        borderRadius: BorderRadius.circular(h / 2),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: bar,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        outerMargin + 12,
        0,
        outerMargin + 12,
        outerMargin,
      ),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        label: 'ניווט ראשי',
        child: bar,
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final NavDestinationData data;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final int index;
  final int count;
  const _NavItem({
    required this.data,
    required this.selected,
    required this.compact,
    required this.onTap,
    required this.index,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final b = Theme.of(context).brightness;
    final color = selected ? scheme.primary : CalioTokens.unselected(b);
    final content = compact
        ? Icon(data.icon, color: color, size: 24)
        : Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(data.icon, color: color, size: 22),
              const SizedBox(height: 2),
              Text(
                data.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          );
    return Semantics(
      selected: selected,
      button: true,
      label: '${data.label}, לשונית ${index + 1} מתוך $count',
      excludeSemantics: true,
      child: _maybeTooltip(
        compact ? data.label : null,
        InkWell(
          onTap: onTap,
          customBorder: const StadiumBorder(),
          child: Container(
            constraints: const BoxConstraints(
              minHeight: CalioTokens.minTapAndroid,
            ),
            alignment: Alignment.center,
            decoration: selected
                ? ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: scheme.primary.withValues(
                      alpha: CalioTokens.selectionBgAlpha,
                    ),
                  )
                : null,
            child: content,
          ),
        ),
      ),
    );
  }

  Widget _maybeTooltip(String? message, Widget child) => message == null
      ? child
      : Tooltip(message: message, excludeFromSemantics: true, child: child);
}
