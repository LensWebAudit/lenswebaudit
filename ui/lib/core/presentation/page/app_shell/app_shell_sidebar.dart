import 'package:flutter/material.dart';

import '../../widget/common.dart';
import 'app_shell_nav_item.dart';
import 'app_shell_nav_tile.dart';

class AppShellSidebar extends StatelessWidget {
  const AppShellSidebar({
    super.key,
    required this.page,
    required this.items,
    required this.queuedCount,
    required this.runningCount,
    required this.serverStatusLabel,
    required this.wsConnected,
    required this.onSelect,
  });

  final String page;
  final List<AppShellNavItem> items;
  final int queuedCount;
  final int runningCount;
  final String serverStatusLabel;
  final bool wsConnected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GlassCard(
      padding: const EdgeInsets.all(14),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.38),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: kUiIconBoxSize + 8,
                    height: kUiIconBoxSize + 8,
                    child: Center(
                      child: Icon(
                        Icons.shield_outlined,
                        color: scheme.primary,
                        size: kUiIconSize + 8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'LensWebAudit',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        color: Color(0xFF111111),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Навигация',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF111111),
                  ),
            ),
            const SizedBox(height: 12),
            for (final item in items) ...[
              AppShellNavTile(
                item: item,
                active: item.key == page,
                onTap: () => onSelect(item.key),
              ),
              const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}
