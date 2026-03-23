part of current_task_page;

extension _CurrentTaskPageTimelineSection on _CurrentTaskPageState {
  Widget _timelineCard(
    BuildContext context,
    List<ProgressItem> events, {
    bool forceAll = false,
  }) {
    final showAll = forceAll || _showAllEvents;
    final startIndex = showAll || events.length <= 5 ? 0 : events.length - 5;
    final visibleEvents = events.sublist(startIndex);

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: showAll ? 'Лента событий' : 'Последние события',
            subtitle: showAll
                ? 'Полная история сообщений по текущей локальной проверке.'
                : 'Последние сообщения о ходе выполнения и смене этапов.',
            trailing: events.isNotEmpty
                ? TextButton(
                    onPressed: forceAll
                        ? null
                        : () =>
                            _updateView(() => _showAllEvents = !_showAllEvents),
                    child: Text(
                      forceAll
                          ? 'Все события'
                          : (_showAllEvents
                              ? 'Скрыть'
                              : 'Показать все (${events.length})'),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 12),
          if (events.isEmpty)
            Text(
              'Событий пока нет.',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Column(
              children: [
                for (var index = 0; index < visibleEvents.length; index++) ...[
                  _timelineRow(
                    context,
                    visibleEvents[index],
                    index == visibleEvents.length - 1,
                  ),
                  if (index != visibleEvents.length - 1)
                    const SizedBox(height: 8),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _timelineRow(BuildContext context, ProgressItem item, bool latest) {
    final scheme = Theme.of(context).colorScheme;
    final status = (item.status ?? '').toLowerCase();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: latest
            ? scheme.primary.withValues(alpha: 0.05)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: latest ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: _statusColor(status, scheme),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _stepTitle(item),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _formatTime(item.timestamp),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _eventDetail(item),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Pill(
            background: _statusColor(status, scheme).withValues(alpha: 0.16),
            child: Text(_eventStatusLabel(status)),
          ),
        ],
      ),
    );
  }
}
