import 'package:flutter/material.dart';

import '../../widget/common.dart';
import 'app_shell_nav_item.dart';

class AppShellNavTile extends StatelessWidget {
  const AppShellNavTile({
    super.key,
    required this.item,
    required this.active,
    required this.onTap,
  });

  final AppShellNavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: active
                ? scheme.primary.withValues(alpha: 0.10)
                : scheme.surface.withValues(alpha: 0.92),
            border: Border.all(
              color: active ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: kUiIconBoxSize,
                height: kUiIconBoxSize,
                child: Center(
                  child: Icon(
                    item.icon,
                    size: kUiIconSize,
                    color: active ? scheme.primary : scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: kUiIconSize,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
