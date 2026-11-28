import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// כותרת קומפקטית: תפריט מימין (RTL), כותרת, פעולות משמאל.
class PageHeader extends StatelessWidget {
  final Widget title;
  final List<Widget> actions;
  final Widget? leading;
  const PageHeader(
      {super.key, required this.title, this.actions = const [], this.leading});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 4, top: 4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('menu-button'),
                tooltip: 'תפריט',
                icon: const Icon(LucideIcons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
              if (leading != null) leading!,
              const SizedBox(width: 4),
              Expanded(child: title),
              ...actions,
            ],
          ),
        ),
      ),
    );
  }
}
