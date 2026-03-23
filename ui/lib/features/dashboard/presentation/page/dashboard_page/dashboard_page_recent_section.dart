part of dashboard_page;

Widget _recentScans(BuildContext context, List<ScanRecord> recent) {
  final nav = AppNavScope.of(context);

  return GlassCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Последние проверки',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Три последних запуска с краткой сводкой по статусу и находкам.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          const Text('История пока пустая. Запустите первую проверку.')
        else ...[
          for (final record in recent) ...[
            _scanRow(context, record),
            if (record != recent.last) const SizedBox(height: 10),
          ],
          const SizedBox(height: 12),
          GhostButton(
            onPressed: () => nav.setPage(AppRoutes.reports),
            child: const Text('Посмотреть больше'),
          ),
        ],
      ],
    ),
  );
}

Widget _scanRow(BuildContext context, ScanRecord record) {
  final nav = AppNavScope.of(context);
  final scheme = Theme.of(context).colorScheme;
  final counts = _countIssues(record.job);
  final total = counts.total;
  final statusColor = _statusAccent(record.status);
  final duration = _formatDuration(_durationForRecord(record));
  final isActive =
      record.status == ScanStatus.running || record.status == ScanStatus.queued;
  final canOpenReport =
      record.status == ScanStatus.completed || record.job['result'] != null;
  final openLabel = isActive ? 'Открыть проверку' : 'Открыть отчёт';
  final onTap = isActive
      ? () => nav.setPage(AppRoutes.scan)
      : canOpenReport
          ? () => nav.setPage(AppRoutes.reports)
          : null;

  return Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Icon(
                    Icons.shield_outlined,
                    size: 20,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.url.isEmpty
                            ? 'Проверка ${record.id}'
                            : record.url,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Старт: ${_formatTime(record.startedAt)} • Длительность: $duration',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(999),
                    border:
                        Border.all(color: statusColor.withValues(alpha: 0.18)),
                  ),
                  child: Text(
                    _statusLabel(record.status),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Pill(
                  background: scheme.surface,
                  child: Text('Находок: $total'),
                ),
                _severityCountPill('high', counts.high),
                _severityCountPill('medium', counts.medium),
                if (counts.low > 0) _severityCountPill('low', counts.low),
                if (counts.info > 0) _severityCountPill('info', counts.info),
              ],
            ),
            if (isActive) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: ProgressBar(value: _statusProgress(record.status)),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${(_statusProgress(record.status) * 100).round()}%',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                  ),
                ],
              ),
            ],
            if (isActive || canOpenReport) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  openLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _severityCountPill(String level, int value) {
  return Pill(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SeverityBadge(level, outlined: false),
        const SizedBox(width: 6),
        Text('$value'),
      ],
    ),
  );
}

Color _statusAccent(ScanStatus status) {
  switch (status) {
    case ScanStatus.completed:
      return const Color(0xFF2E7D32);
    case ScanStatus.running:
      return const Color(0xFF1565C0);
    case ScanStatus.queued:
      return const Color(0xFFD97706);
    case ScanStatus.failed:
    case ScanStatus.error:
      return const Color(0xFFC62828);
    case ScanStatus.canceled:
      return const Color(0xFF64748B);
    case ScanStatus.idle:
      return const Color(0xFF64748B);
  }
}
