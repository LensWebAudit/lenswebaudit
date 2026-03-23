import 'package:flutter/material.dart';

import '../../widget/common.dart';
import 'app_shell_nav_item.dart';

class AppShellTopbar extends StatelessWidget {
  const AppShellTopbar({
    super.key,
    required this.item,
    required this.hasActiveScan,
    required this.onOpenScan,
    this.showMenu = false,
  });

  final AppShellNavItem item;
  final bool hasActiveScan;
  final bool showMenu;
  final VoidCallback onOpenScan;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (showMenu) ...[
            Builder(
              builder: (context) => GlassIconButton(
                icon: Icons.menu,
                onPressed: () => Scaffold.of(context).openDrawer(),
                tooltip: 'Открыть меню',
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.label,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          GradientButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            onPressed: onOpenScan,
            child: Row(
              children: [
                Icon(
                  hasActiveScan
                      ? Icons.radar_outlined
                      : Icons.add_circle_outline,
                ),
                const SizedBox(width: 6),
                Text(
                  hasActiveScan ? 'Открыть текущую' : 'Новая проверка',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
