part of new_scan_page;

extension _NewScanPageTargetProfileSection on _NewScanPageState {
  Widget _stepTarget() {
    final state = AppStateScope.of(context);
    final error = _targetError();
    final facts = _targetFacts();
    final warnings = _targetWarnings();
    final boundProfile = _matchedBoundProfile(state);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Адрес цели',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _url,
          decoration: InputDecoration(
            hintText: 'https://service.example.com',
            prefixIcon: const Icon(Icons.link),
            labelText: 'URL',
            errorText: error,
          ),
          onChanged: (value) {
            state.setDraftUrl(value);
            _updateView(() {});
          },
        ),
        const SizedBox(height: 10),
        const HelpText(
          'Используйте только те цели, на проверку которых у вас есть разрешение.',
        ),
        if (facts.isNotEmpty) ...[
          const SizedBox(height: 14),
          _factGrid(facts, minTileWidth: 180, maxColumns: 4),
        ],
        if (boundProfile != null) ...[
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Для этой цели найден профиль "${boundProfile.name}"',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  boundProfile.note.trim().isEmpty
                      ? 'Если не менять выбор вручную, этот профиль применится автоматически.'
                      : boundProfile.note.trim(),
                ),
                const SizedBox(height: 10),
                GhostButton(
                  onPressed: () => _updateView(() => _step = 2),
                  child: const Text('Посмотреть профиль'),
                ),
              ],
            ),
          ),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 14),
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        size: 18, color: scheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Что учитывать перед запуском',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final warning in warnings) ...[
                  _warningBullet(warning),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _stepProfile() {
    final state = AppStateScope.of(context);
    final boundProfile = _matchedBoundProfile(state);
    final usingBound = _usesBoundProfile(state);
    final config = _effectiveConfig(state);
    final facts = _profileFacts(state, config);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Профиль сканирования',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 10),
        if (boundProfile != null) ...[
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  usingBound
                      ? 'Сейчас будет применён привязанный профиль "${boundProfile.name}"'
                      : 'Для этой цели есть привязанный профиль "${boundProfile.name}"',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  boundProfile.note.trim().isEmpty
                      ? 'Вы можете оставить его или вручную выбрать один из пресетов ниже.'
                      : boundProfile.note.trim(),
                ),
                const SizedBox(height: 10),
                UniformWrapGrid(
                  minItemWidth: 220,
                  maxColumns: 2,
                  children: [
                    if (!usingBound)
                      GhostButton(
                        onPressed: _useBoundProfile,
                        child: const Text('Вернуться к привязанному профилю'),
                      ),
                    GhostButton(
                      onPressed: () =>
                          AppNavScope.of(context).setPage(AppRoutes.settings),
                      child: const Text('Открыть настройки'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        UniformWrapGrid(
          minItemWidth: 220,
          maxColumns: 3,
          spacing: 12,
          children: scanConfigPresets
              .where((preset) => preset.key != 'current')
              .map(
                (preset) => _profileCard(
                  preset.key,
                  preset.label,
                  preset.description,
                  selected: !usingBound && _profile == preset.key,
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 14),
        _factGrid(facts, minTileWidth: 200, maxColumns: 4),
        const SizedBox(height: 12),
        SoftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _profileAudience(state),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              Text(_profileLoadHint(state, config)),
              const SizedBox(height: 10),
              UniformWrapGrid(
                minItemWidth: 220,
                maxColumns: 2,
                children: [
                  GhostButton(
                    onPressed: () =>
                        AppNavScope.of(context).setPage(AppRoutes.settings),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Открыть настройки'),
                        SizedBox(width: 6),
                        Icon(Icons.arrow_outward, size: 16),
                      ],
                    ),
                  ),
                  if (boundProfile != null && !usingBound)
                    GhostButton(
                      onPressed: _useBoundProfile,
                      child: const Text('Использовать привязанный профиль'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileCard(
    String key,
    String title,
    String subtitle, {
    required bool selected,
  }) {
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _pickProfile(key),
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.08)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 108),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_circle, size: 18, color: scheme.primary),
                  ],
                ),
                const SizedBox(height: 6),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _warningBullet(String text) {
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

  Widget _factGrid(
    List<_LaunchFact> facts, {
    required double minTileWidth,
    required int maxColumns,
    double spacing = 10,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (facts.isEmpty) {
          return const SizedBox.shrink();
        }

        final widthColumns =
            (constraints.maxWidth / minTileWidth).floor().clamp(1, maxColumns);
        final columns =
            widthColumns.clamp(1, facts.length.clamp(1, maxColumns));
        final rows = <List<_LaunchFact>>[];

        for (var index = 0; index < facts.length; index += columns) {
          final end =
              index + columns < facts.length ? index + columns : facts.length;
          rows.add(facts.sublist(index, end));
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var itemIndex = 0;
                        itemIndex < rows[rowIndex].length;
                        itemIndex++) ...[
                      Expanded(
                        child: _StaticSummaryItem(
                          title: rows[rowIndex][itemIndex].title,
                          value: rows[rowIndex][itemIndex].value,
                        ),
                      ),
                      if (itemIndex != rows[rowIndex].length - 1)
                        SizedBox(width: spacing),
                    ],
                    for (var filler = rows[rowIndex].length;
                        filler < columns;
                        filler++) ...[
                      if (filler > 0) SizedBox(width: spacing),
                      const Expanded(child: SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
              if (rowIndex != rows.length - 1) SizedBox(height: spacing),
            ],
          ],
        );
      },
    );
  }
}
