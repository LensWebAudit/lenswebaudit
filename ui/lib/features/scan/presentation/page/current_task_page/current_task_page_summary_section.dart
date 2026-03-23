part of current_task_page;

extension _CurrentTaskPageSummarySection on _CurrentTaskPageState {
  Widget _emptyState(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            title: 'Текущая проверка',
            subtitle:
                'Сейчас нет активных запусков. После старта новой задачи здесь появятся этапы, события и состояние среды.',
          ),
          const SizedBox(height: 12),
          SoftCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0x1A1F5EFF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.radar_outlined,
                    color: Color(0xFF1F5EFF),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Экран будет показывать прогресс запуска, активный этап, последние события и ключевые параметры текущей проверки.',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GradientButton(
            onPressed: () => AppNavScope.of(context).setPage(AppRoutes.scan),
            child: const Row(
              children: [
                Icon(Icons.add, size: 18),
                SizedBox(width: 6),
                Text('Новая проверка'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCard(
    BuildContext context, {
    required String scanId,
    required String target,
    required ScanStatus status,
    required double progress,
    required Duration? elapsed,
    required Duration? eta,
    required String currentStage,
    required _CurrentTaskView view,
    required int completedStages,
    required int totalStages,
    required int eventCount,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final canStop = status == ScanStatus.running || status == ScanStatus.queued;

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 980;

          final summary = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                title: target.isEmpty ? 'Текущая проверка' : target,
                subtitle:
                    '${_scanStatusLabel(status)} · этап: $currentStage · ID: ${scanId.isEmpty ? '-' : scanId}',
                trailing: canStop
                    ? GhostButton(
                        onPressed: scanId.isEmpty
                            ? null
                            : () => _confirmStop(context, scanId),
                        child: Row(
                          children: [
                            Icon(Icons.stop_circle,
                                size: 16, color: scheme.error),
                            const SizedBox(width: 6),
                            Text(
                              'Остановить',
                              style: TextStyle(color: scheme.error),
                            ),
                          ],
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: ProgressBar(value: progress)),
                  const SizedBox(width: 10),
                  Text(
                    '${(progress * 100).round()}%',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _taskMetaPill(context, 'Статус', _scanStatusLabel(status)),
                  _taskMetaPill(context, 'Прошло', _formatDuration(elapsed)),
                  _taskMetaPill(context, 'Осталось', _formatDuration(eta)),
                  _taskMetaPill(
                      context, 'Этапы', '$completedStages/$totalStages'),
                  _taskMetaPill(context, 'События', '$eventCount'),
                ],
              ),
            ],
          );

          final sidePanel = SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Сводка',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 10),
                _summaryFactRow(context, 'Режим', _scanStatusLabel(status)),
                const SizedBox(height: 8),
                _summaryFactRow(context, 'Активный этап', currentStage),
                const SizedBox(height: 8),
                _summaryFactRow(
                    context, 'Готовность', '${(progress * 100).round()}%'),
                const SizedBox(height: 8),
                _summaryFactRow(context, 'Лента', '$eventCount событий'),
              ],
            ),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 8, child: summary),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: sidePanel),
                  ],
                )
              else ...[
                summary,
                const SizedBox(height: 14),
                sidePanel,
              ],
              const SizedBox(height: 16),
              _taskMenu(
                  context, view, completedStages, totalStages, eventCount),
            ],
          );
        },
      ),
    );
  }

  Widget _taskMenu(
    BuildContext context,
    _CurrentTaskView view,
    int completedStages,
    int totalStages,
    int eventCount,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 860;
        final tiles = [
          _taskMenuButton(
            context,
            icon: Icons.grid_view_rounded,
            label: 'Обзор',
            detail: 'Главная сводка и среда запуска',
            active: view == _CurrentTaskView.overview,
            onTap: () => _updateView(() => _view = _CurrentTaskView.overview),
          ),
          _taskMenuButton(
            context,
            icon: Icons.checklist_rounded,
            label: 'Этапы',
            detail: 'Завершено $completedStages из $totalStages',
            active: view == _CurrentTaskView.stages,
            onTap: () => _updateView(() => _view = _CurrentTaskView.stages),
          ),
          _taskMenuButton(
            context,
            icon: Icons.receipt_long_rounded,
            label: 'События',
            detail: '$eventCount сообщений в ленте',
            active: view == _CurrentTaskView.events,
            onTap: () => _updateView(() => _view = _CurrentTaskView.events),
          ),
        ];

        if (wide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[0]),
                const SizedBox(width: 10),
                Expanded(child: tiles[1]),
                const SizedBox(width: 10),
                Expanded(child: tiles[2]),
              ],
            ),
          );
        }

        return Column(
          children: [
            tiles[0],
            const SizedBox(height: 10),
            tiles[1],
            const SizedBox(height: 10),
            tiles[2],
          ],
        );
      },
    );
  }

  Widget _taskMetaPill(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
          ),
        ],
      ),
    );
  }

  Widget _summaryFactRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 92,
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }

  Widget _taskMenuButton(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String detail,
    required bool active,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: active
                ? scheme.primary.withValues(alpha: 0.08)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: active
                      ? scheme.primary.withValues(alpha: 0.14)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: active ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: active ? scheme.primary : scheme.onSurface,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(detail, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infraCard(BuildContext context, AppState state) {
    final serverStatus =
        state.serverStatus == ServerStatus.running ? 'completed' : 'pending';
    final wsStatus = state.wsConnected ? 'completed' : 'pending';
    final activeStatus =
        state.scanConfig.active.enabled ? 'completed' : 'pending';

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Режим и среда',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Текущее состояние локального рантайма и параметров запуска.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          _infraRow(
            context,
            'Go-сервер',
            serverStatus,
            _serverStateLabel(state.serverStatus),
          ),
          const SizedBox(height: 8),
          _infraRow(
            context,
            'Канал событий',
            wsStatus,
            state.wsConnected ? 'Подключен' : 'Отключен',
          ),
          const SizedBox(height: 8),
          _infraRow(
            context,
            'Активные проверки',
            activeStatus,
            state.scanConfig.active.enabled ? 'Включены' : 'Отключены',
          ),
          const SizedBox(height: 12),
          SoftCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Параметры запуска',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _taskMetaPill(
                      context,
                      'Профиль',
                      _scanProfileLabel(state.scanConfig),
                    ),
                    _taskMetaPill(
                      context,
                      'Глубина',
                      '${state.scanConfig.maxDepth}',
                    ),
                    _taskMetaPill(
                      context,
                      'Страницы',
                      '${state.scanConfig.maxPages}',
                    ),
                    _taskMetaPill(
                      context,
                      'Active req',
                      '${state.scanConfig.active.maxRequests}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infraRow(
    BuildContext context,
    String title,
    String status,
    String detail,
  ) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: _statusColor(status, scheme),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          Text(detail, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
