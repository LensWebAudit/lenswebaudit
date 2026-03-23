part of current_task_page;

extension _CurrentTaskPageStagesSection on _CurrentTaskPageState {
  Widget _processCard(
    BuildContext context,
    List<_TaskStage> stages,
    Map<String, _StageState> stageStates,
  ) {
    final completed = _completedStages(stages, stageStates);
    final total = stages.length;

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Этапы выполнения',
            subtitle:
                'Завершено $completed из $total ключевых блоков проверки.',
            trailing: TextButton(
              onPressed: () => _updateView(() => _showStages = !_showStages),
              child: Text(_showStages ? 'Скрыть' : 'Показать'),
            ),
          ),
          if (_showStages) ...[
            const SizedBox(height: 14),
            for (final stage in stages) ...[
              _processRow(context, stage, stageStates[stage.key]),
              if (stage != stages.last) const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }

  Widget _processRow(
    BuildContext context,
    _TaskStage stage,
    _StageState? state,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final status = state?.status ?? 'pending';
    final detail = state?.detail ?? stage.hint ?? 'Ожидание этапа';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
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
                      stage.title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(detail, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Pill(
                background:
                    _statusColor(status, scheme).withValues(alpha: 0.16),
                child: Text(_eventStatusLabel(status)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ProgressBar(value: _statusProgress(status)),
        ],
      ),
    );
  }
}
