import 'package:flutter/material.dart';

import '../../../domain/entity/system_models.dart';
import '../../../domain/router/app_routes.dart';

class AppShellNavItem {
  const AppShellNavItem({
    required this.key,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final String key;
  final String label;
  final String subtitle;
  final IconData icon;
}

List<AppShellNavItem> buildAppShellNavItems({required bool hasActiveScan}) {
  return [
    const AppShellNavItem(
      key: AppRoutes.dashboard,
      label: 'Обзор',
      subtitle: 'Статистика, риски и быстрые действия',
      icon: Icons.space_dashboard_outlined,
    ),
    AppShellNavItem(
      key: AppRoutes.scan,
      label: hasActiveScan ? 'Текущая проверка' : 'Новая проверка',
      subtitle: hasActiveScan
          ? 'Прогресс и состояние сканирования'
          : 'Запуск локального аудита',
      icon: hasActiveScan ? Icons.radar_outlined : Icons.play_circle_outline,
    ),
    const AppShellNavItem(
      key: AppRoutes.reports,
      label: 'Отчеты',
      subtitle: 'История запусков и итоговые данные',
      icon: Icons.fact_check_outlined,
    ),
    const AppShellNavItem(
      key: AppRoutes.logs,
      label: 'Журнал',
      subtitle: 'События интерфейса и сервера',
      icon: Icons.article_outlined,
    ),
    const AppShellNavItem(
      key: AppRoutes.settings,
      label: 'Настройки',
      subtitle: 'Параметры локальных проверок',
      icon: Icons.tune_outlined,
    ),
    const AppShellNavItem(
      key: AppRoutes.help,
      label: 'Справка',
      subtitle: 'Подсказки по запуску и результатам',
      icon: Icons.help_outline,
    ),
  ];
}

String appShellServerStatusLabel(ServerStatus status) {
  if (status == ServerStatus.running) return 'работает';
  if (status == ServerStatus.starting) return 'запускается';
  if (status == ServerStatus.error) return 'ошибка';
  return 'остановлен';
}
