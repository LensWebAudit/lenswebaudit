part of dashboard_page;

Widget _heroCard(BuildContext context, _DashboardStats stats) {
  return GlassCard(
    padding: const EdgeInsets.all(20),
    radius: 28,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 920;
        final summary = _heroSummary(context, stats);
        final insights = _heroInsights(context, stats);

        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              summary,
              const SizedBox(height: 14),
              insights,
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 7, child: summary),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: insights),
            ],
          ),
        );
      },
    ),
  );
}

Widget _heroSummary(BuildContext context, _DashboardStats stats) {
  final scheme = Theme.of(context).colorScheme;
  final statusColor =
      stats.hasActiveScan ? const Color(0xFF1565C0) : const Color(0xFF2E7D32);

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: statusColor.withValues(alpha: 0.16)),
        ),
        child: Text(
          stats.hasActiveScan ? 'Сводка и текущий запуск' : 'Сводка по истории',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
        ),
      ),
      const SizedBox(height: 14),
      Text(
        'Проверки и история',
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1,
            ),
      ),
      const SizedBox(height: 8),
      Text(
        _heroDescription(stats),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
      ),
      const SizedBox(height: 14),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _heroMeta(context, stats),
      ),
      if (stats.hasActiveScan) ...[
        const SizedBox(height: 14),
        SoftCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      stats.currentStep == null
                          ? 'Проверка выполняется'
                          : 'Текущий этап: ${stats.currentStep}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  Text(
                    '${(stats.progress * 100).round()}%',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.primary,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ProgressBar(value: stats.progress),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (stats.activeRecord != null)
                    Pill(child: Text(_recordTitle(stats.activeRecord!))),
                  if (stats.activeElapsed != null)
                    Pill(
                      child: Text(
                        'Прошло: ${_formatDuration(stats.activeElapsed)}',
                      ),
                    ),
                  if (stats.eta != null)
                    Pill(
                      child: Text(
                        'Осталось: ${_formatDuration(stats.eta)}',
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

String _heroDescription(_DashboardStats stats) {
  final parts = <String>[
    'всего запусков: ${stats.reports}',
    'целей: ${stats.uniqueTargets}',
    'завершено: ${stats.completed}',
  ];

  if (stats.problemRuns > 0) {
    parts.add('с ошибкой: ${stats.problemRuns}');
  }
  if (stats.averageDuration != null) {
    parts.add('среднее время: ${_formatDuration(stats.averageDuration)}');
  }
  if (stats.hasActiveScan && stats.activeRecord != null) {
    parts.add('в работе: ${_recordTitle(stats.activeRecord!)}');
  }

  return '${parts.join(', ')}.';
}

List<Widget> _heroMeta(BuildContext context, _DashboardStats stats) {
  final items = <Widget>[
    _heroMetaPill(
      context,
      icon: Icons.fact_check_outlined,
      label: 'Проверок: ${stats.reports}',
    ),
    _heroMetaPill(
      context,
      icon: Icons.language_rounded,
      label: 'Целей: ${stats.uniqueTargets}',
    ),
    _heroMetaPill(
      context,
      icon: Icons.task_alt_rounded,
      label: 'Завершено: ${stats.completed}',
    ),
    _heroMetaPill(
      context,
      icon: Icons.today_outlined,
      label: 'Сегодня: ${stats.startedToday}',
    ),
  ];

  if (stats.running > 0) {
    items.add(
      _heroMetaPill(
        context,
        icon: Icons.radar_outlined,
        label: 'В работе: ${stats.running}',
      ),
    );
  }
  if (stats.queued > 0) {
    items.add(
      _heroMetaPill(
        context,
        icon: Icons.schedule_rounded,
        label: 'В очереди: ${stats.queued}',
      ),
    );
  }

  return items;
}

Widget _heroMetaPill(
  BuildContext context, {
  required IconData icon,
  required String label,
}) {
  final scheme = Theme.of(context).colorScheme;

  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: scheme.outlineVariant),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: scheme.primary),
        const SizedBox(width: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
        ),
      ],
    ),
  );
}

String _recordTitle(ScanRecord record) {
  final url = record.url.trim();
  if (url.isNotEmpty) {
    return url;
  }
  return 'Проверка ${record.id}';
}

Widget _heroInsights(BuildContext context, _DashboardStats stats) {
  return SoftCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Находки по всей истории',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          stats.issueTotals.total == 0
              ? 'По сохранённым проверкам проблем пока не обнаружено.'
              : 'Всего находок: ${stats.issueTotals.total}. Высоких: ${stats.issueTotals.highPriority}.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _heroValueTile(
                context,
                label: 'Среднее время',
                value: _formatDuration(stats.averageDuration),
                icon: Icons.timer_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _heroValueTile(
                context,
                label: 'Ошибочных',
                value: '${stats.problemRuns}',
                icon: Icons.error_outline,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _severityCountPill('high', stats.issueTotals.high),
            _severityCountPill('medium', stats.issueTotals.medium),
            _severityCountPill('low', stats.issueTotals.low),
            if (stats.issueTotals.info > 0)
              _severityCountPill('info', stats.issueTotals.info),
          ],
        ),
        if (stats.riskiestTarget != null) ...[
          const SizedBox(height: 12),
          _heroRiskLine(context, stats.riskiestTarget!),
        ],
      ],
    ),
  );
}

Widget _heroValueTile(
  BuildContext context, {
  required String label,
  required String value,
  required IconData icon,
}) {
  final scheme = Theme.of(context).colorScheme;

  return Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: scheme.surface.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: scheme.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: scheme.primary),
        const SizedBox(height: 10),
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
  );
}

Widget _heroRiskLine(BuildContext context, _RiskTarget target) {
  final scheme = Theme.of(context).colorScheme;

  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFD97706).withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: scheme.outlineVariant),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.warning_amber_rounded,
          size: 18,
          color: Color(0xFFD97706),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Самая проблемная цель: ${target.target} (${target.highPriority})',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}
