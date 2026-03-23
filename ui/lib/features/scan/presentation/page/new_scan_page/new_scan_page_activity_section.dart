part of new_scan_page;

extension _NewScanPageActivitySection on _NewScanPageState {
  Widget _activity(AppState state) {
    final hasActiveLaunch = _hasActiveDraftLaunch(state);
    final events = _collectEvents(state);
    final scheme = Theme.of(context).colorScheme;
    final isRunning = hasActiveLaunch &&
        (state.scanStatus == ScanStatus.running ||
            state.scanStatus == ScanStatus.queued);

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Состояние проверки',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasActiveLaunch
                          ? 'Последние этапы и сообщения локального процесса.'
                          : 'До старта здесь ничего не показывается из прошлых запусков.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Pill(
                    child: Text(
                      state.wsConnected
                          ? 'События включены'
                          : 'События отключены',
                    ),
                  ),
                  Pill(
                    background: isRunning
                        ? scheme.primary.withValues(alpha: 0.12)
                        : null,
                    child: Text(
                      isRunning ? 'Выполняется' : 'Запуск не начат',
                    ),
                  ),
                  Pill(child: Text('Событий: ${events.length}')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (events.isEmpty)
            Text(
              hasActiveLaunch
                  ? 'Событий пока нет. После запуска здесь появится прогресс.'
                  : 'Это предзапусковая сводка. Лог появится только после старта новой проверки.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Column(
              children: [
                for (var index = 0; index < events.length; index++) ...[
                  _activityRow(events[index], index == events.length - 1),
                  if (index != events.length - 1) const SizedBox(height: 8),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _activityRow(_AgentEvent event, bool latest) {
    final scheme = Theme.of(context).colorScheme;
    final color = _statusColor(event.status, scheme);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: latest ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  event.detail,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Pill(
                background: color.withValues(alpha: 0.16),
                child: Text(_eventStatusLabel(event.status)),
              ),
              const SizedBox(height: 4),
              Text(
                _formatEventTime(event.timestamp),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
