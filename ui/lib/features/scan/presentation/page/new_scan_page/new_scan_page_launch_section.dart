part of new_scan_page;

extension _NewScanPageLaunchSection on _NewScanPageState {
  Widget _stepLaunch(AppState state) {
    final config = _effectiveConfig(state);
    final warnings = _launchWarnings(config);
    final checklist = _launchChecklist(state, config);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Параметры запуска',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Итоговая конфигурация для текущего запуска.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: _profileFacts(state, config)
                    .map(
                      (fact) => SizedBox(
                        width: 200,
                        child: _StaticSummaryItem(
                          title: fact.title,
                          value: fact.value,
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Text(
                'Что произойдет',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              for (final item in checklist) ...[
                _launchBullet(item),
              ],
              if (warnings.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Предупреждения',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 8),
                for (final warning in warnings) ...[
                  _launchBullet(warning),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _activity(state),
      ],
    );
  }

  Widget _launchBullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• '),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
