part of new_scan_page;

extension _NewScanPageWizardSection on _NewScanPageState {
  Widget _wizardCard(AppState state) {
    final canQuickStart = _targetError() == null;

    return GlassCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Новая проверка',
            subtitle:
                'Настройте цель, выберите профиль и запустите локальные проверки.',
          ),
          const SizedBox(height: 14),
          UniformWrapGrid(
            minItemWidth: 170,
            maxColumns: 3,
            children: [
              _stepChip(1, 'Цель'),
              _stepChip(2, 'Профиль'),
              _stepChip(3, 'Запуск'),
            ],
          ),
          const SizedBox(height: 16),
          if (_step == 1) _stepTarget(),
          if (_step == 2) _stepProfile(),
          if (_step == 3) _stepLaunch(state),
          const SizedBox(height: 16),
          UniformWrapGrid(
            minItemWidth: 180,
            maxColumns: 3,
            children: [
              if (_step != 1)
                GhostButton(
                  onPressed: () => _updateView(() => _step -= 1),
                  child: const Text('Назад'),
                ),
              if (canQuickStart)
                GhostButton(
                  onPressed: () => _startConfiguredScan(state),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.flash_on_rounded, size: 18),
                      SizedBox(width: 6),
                      Text('Быстрый старт'),
                    ],
                  ),
                ),
              if (_step < 3)
                GradientButton(
                  onPressed:
                      _canNext() ? () => _updateView(() => _step += 1) : null,
                  child: const Row(
                    children: [
                      Text('Далее'),
                      SizedBox(width: 6),
                      Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                )
              else
                GradientButton(
                  onPressed: () => _startConfiguredScan(state),
                  child: const Row(
                    children: [
                      Icon(Icons.radar, size: 18),
                      SizedBox(width: 6),
                      Text('Запустить'),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepChip(int index, String label) {
    final active = _step == index;
    final scheme = Theme.of(context).colorScheme;
    final accent = _stepAccent(context, index);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: 0.08)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active ? scheme.primary : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: active ? scheme.primary : scheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: active ? scheme.primary : scheme.outlineVariant,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$index',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: active ? Colors.white : scheme.onSurface,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            _stepCaption(AppStateScope.of(context), index),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: accent,
                ),
          ),
        ],
      ),
    );
  }
}
