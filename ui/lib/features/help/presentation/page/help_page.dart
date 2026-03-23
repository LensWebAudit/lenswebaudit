import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../domain/entity/help_guide_models.dart';
import '../../domain/service/help_guides_repository.dart';

class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  static const _resourceGroupOrder = <String>[
    'Сначала прочитать',
    'Документация',
    'Дополнительно',
  ];

  final TextEditingController _search = TextEditingController();
  final HelpGuidesRepository _repository = const HelpGuidesRepository();
  final Set<String> _activeTags = <String>{};
  final Set<String> _expandedGuideTags = <String>{};
  bool _showFilterTags = false;

  List<HelpGuideEntry> _entries = const <HelpGuideEntry>[];
  bool _loading = true;
  String? _loadError;
  String? _selectedId;
  String? _scheduledFocusId;

  @override
  void initState() {
    super.initState();
    _search.addListener(_handleSearchChanged);
    _loadEntries();
  }

  @override
  void dispose() {
    _search
      ..removeListener(_handleSearchChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    _maybeOpenFocusedGuide(state);

    final allTags = _collectTags(_entries);
    final filtered = _filteredEntries();
    final selected = _selectedEntry();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          _statusCard(
            title: 'Справка загружается',
            message: 'Подтягиваем базу знаний и материалы по типовым причинам.',
            loading: true,
          )
        else if (_loadError != null)
          _statusCard(
            title: 'Справка недоступна',
            message: _loadError!,
            loading: false,
            trailing: GhostButton(
              onPressed: _loadEntries,
              child: const Text('Повторить'),
            ),
          )
        else if (selected == null) ...[
          _filtersCard(allTags),
          const SizedBox(height: 16),
          _cardsCard(filtered),
        ] else
          _detailView(selected),
      ],
    );
  }

  Future<void> _loadEntries() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final entries = await _repository.loadEntries();
      if (!mounted) return;
      entries.sort(_compareEntries);
      setState(() {
        _entries = entries;
        _loading = false;
        _loadError = null;
        if (_selectedId != null && !_containsEntry(_selectedId!, entries)) {
          _selectedId = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Не удалось загрузить материалы: $error';
      });
    }
  }

  void _handleSearchChanged() {
    if (!mounted) return;
    setState(() {});
  }

  bool _tagsExpanded(String entryId) => _expandedGuideTags.contains(entryId);

  void _toggleGuideTags(String entryId) {
    setState(() {
      if (_expandedGuideTags.contains(entryId)) {
        _expandedGuideTags.remove(entryId);
      } else {
        _expandedGuideTags.add(entryId);
      }
    });
  }

  void _maybeOpenFocusedGuide(AppState state) {
    final focusId = state.faqFocusId?.trim();
    if (focusId == null || focusId.isEmpty) {
      _scheduledFocusId = null;
      return;
    }
    if (_loading) return;
    if (_scheduledFocusId == focusId) return;

    _scheduledFocusId = focusId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final entry = _findById(focusId);
      if (entry != null) {
        setState(() {
          _search.clear();
          _activeTags.clear();
          _selectedId = entry.id;
        });
      }
      _scheduledFocusId = null;
      state.setFaqFocus(null);
    });
  }

  Widget _statusCard({
    required String title,
    required String message,
    required bool loading,
    Widget? trailing,
  }) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: title,
            subtitle: message,
            trailing: trailing,
          ),
          if (loading) ...[
            const SizedBox(height: 12),
            const ProgressBar(value: 0.56),
          ],
        ],
      ),
    );
  }

  Widget _filtersCard(List<String> tags) {
    final hasFilters = _search.text.trim().isNotEmpty || _activeTags.isNotEmpty;
    final showTagFilters = _showFilterTags || _activeTags.isNotEmpty;

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Справка и гайды',
            subtitle:
                'Сначала выберите причину в коротком списке, а подробную статью откройте только для нужной записи.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              labelText: 'Поиск по названию, коду и тексту гайда',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Теги',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const Spacer(),
              GhostButton(
                onPressed: () {
                  setState(() {
                    _showFilterTags = !_showFilterTags;
                  });
                },
                child: Text(
                  showTagFilters ? 'Скрыть теги' : 'Показать теги',
                ),
              ),
              if (hasFilters) const SizedBox(width: 8),
              if (hasFilters)
                GhostButton(
                  onPressed: () {
                    setState(() {
                      _search.clear();
                      _activeTags.clear();
                    });
                  },
                  child: const Text('Сбросить'),
                ),
            ],
          ),
          if (showTagFilters) ...[
            const SizedBox(height: 8),
            if (tags.isEmpty)
              const HelpText('Теги появятся после загрузки записей.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tags
                    .map(
                      (tag) => FilterChip(
                        selected: _activeTags.contains(tag),
                        label: Text(tag),
                        onSelected: (_) {
                          setState(() {
                            if (_activeTags.contains(tag)) {
                              _activeTags.remove(tag);
                            } else {
                              _activeTags.add(tag);
                            }
                          });
                        },
                      ),
                    )
                    .toList(),
              ),
          ],
        ],
      ),
    );
  }

  Widget _cardsCard(List<HelpGuideEntry> entries) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Карточки гайдов',
            subtitle:
                'Карточка показывает только суть. Подробная статья откроется по нажатию.',
          ),
          const SizedBox(height: 12),
          if (entries.isEmpty)
            const Text(
              'Ничего не найдено. Уберите часть тегов или измените строку поиска.',
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = _cardColumns(constraints.maxWidth);
                final rows = _guideRows(entries, columns);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var rowIndex = 0;
                        rowIndex < rows.length;
                        rowIndex++) ...[
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var itemIndex = 0;
                                itemIndex < rows[rowIndex].length;
                                itemIndex++) ...[
                              Expanded(
                                child: _guideCard(rows[rowIndex][itemIndex]),
                              ),
                              if (itemIndex != rows[rowIndex].length - 1)
                                const SizedBox(width: 12),
                            ],
                            for (var filler = rows[rowIndex].length;
                                filler < columns;
                                filler++) ...[
                              if (filler > 0) const SizedBox(width: 12),
                              const Expanded(child: SizedBox.shrink()),
                            ],
                          ],
                        ),
                      ),
                      if (rowIndex != rows.length - 1)
                        const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _guideCard(HelpGuideEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final expandedTags = _tagsExpanded(entry.id);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openEntry(entry),
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (entry.category.isNotEmpty)
                        Pill(
                          background: scheme.surface,
                          child: Text(entry.category),
                        ),
                      Pill(
                        background: scheme.surface,
                        child: Text(_kindLabel(entry.kind)),
                      ),
                      if (entry.severity != null)
                        SeverityBadge(entry.severity!, outlined: false),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    entry.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.listSummary.isEmpty
                        ? entry.summary
                        : entry.listSummary,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.35,
                        ),
                  ),
                ],
              ),
              const Spacer(),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.tags.isNotEmpty)
                          _tagsToggle(
                            entryId: entry.id,
                            expanded: expandedTags,
                          ),
                        if (expandedTags)
                          ...entry.tags.map(
                            (tag) => Pill(
                              background:
                                  scheme.surface.withValues(alpha: 0.92),
                              child: Text(tag),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _openGuideAction(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tagsToggle({
    required String entryId,
    required bool expanded,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _toggleGuideTags(entryId),
        borderRadius: BorderRadius.circular(999),
        child: _tagsToggleContent(expanded),
      ),
    );
  }

  Widget _tagsToggleContent(bool expanded) {
    return Pill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(expanded ? 'Скрыть теги' : 'Теги'),
          const SizedBox(width: 4),
          Icon(
            expanded
                ? Icons.keyboard_arrow_up_rounded
                : Icons.keyboard_arrow_down_rounded,
            size: 14,
          ),
        ],
      ),
    );
  }

  Widget _openGuideAction() {
    final scheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Открыть',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(width: 4),
        Icon(
          Icons.arrow_forward_rounded,
          size: 18,
          color: scheme.primary,
        ),
      ],
    );
  }

  List<List<HelpGuideEntry>> _guideRows(
    List<HelpGuideEntry> entries,
    int columns,
  ) {
    final rows = <List<HelpGuideEntry>>[];
    for (var index = 0; index < entries.length; index += columns) {
      final end =
          index + columns < entries.length ? index + columns : entries.length;
      rows.add(entries.sublist(index, end));
    }
    return rows;
  }

  Widget _detailView(HelpGuideEntry entry) {
    final relatedEntries = _relatedEntries(entry);
    final resourceGroups = _groupedResources(entry.resources);
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _resourcesCard(resourceGroups),
        if (relatedEntries.isNotEmpty) ...[
          const SizedBox(height: 12),
          _relatedCard(relatedEntries),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _detailHeader(entry),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1160;
            final main = _detailContent(entry);

            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  main,
                  const SizedBox(height: 16),
                  side,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 8, child: main),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: side),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _detailHeader(HelpGuideEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final summary =
        entry.summary.isNotEmpty ? entry.summary : entry.listSummary;
    final expandedTags = _tagsExpanded(entry.id);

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
                      entry.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    if (summary.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        summary,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              height: 1.4,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GhostButton(
                onPressed: _closeEntry,
                child: const Text('Назад к гайдам'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (entry.category.isNotEmpty)
                Pill(
                  background: scheme.surface,
                  child: Text(entry.category),
                ),
              Pill(
                background: scheme.surface,
                child: Text(_kindLabel(entry.kind)),
              ),
              if (entry.severity != null)
                SeverityBadge(entry.severity!, outlined: false),
              if (entry.tags.isNotEmpty)
                _tagsToggle(
                  entryId: entry.id,
                  expanded: expandedTags,
                ),
            ],
          ),
          if (expandedTags && entry.tags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: entry.tags
                  .map(
                    (tag) => Pill(
                      background: scheme.surface.withValues(alpha: 0.92),
                      child: Text(tag),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  List<_ArticleSectionContent> _detailSections(HelpGuideEntry entry) {
    final sections = <_ArticleSectionContent>[];

    for (final section in _visibleSections(entry)) {
      sections.add(
        _ArticleSectionContent(
          title: section.title,
          paragraphs: section.bullets ? const [] : section.body,
          bullets: section.bullets ? section.body : const [],
        ),
      );
    }

    if (entry.lookFor.isNotEmpty) {
      sections.add(
        _ArticleSectionContent(
          title: 'На что посмотреть в системе',
          bullets: entry.lookFor,
        ),
      );
    }

    if (entry.commonCauses.isNotEmpty) {
      sections.add(
        _ArticleSectionContent(
          title: 'Частые причины',
          bullets: entry.commonCauses,
        ),
      );
    }

    if (entry.verifySteps.isNotEmpty) {
      sections.add(
        _ArticleSectionContent(
          title: 'Как проверить после изменения',
          bullets: entry.verifySteps,
        ),
      );
    }

    if (sections.isEmpty) {
      sections.add(
        const _ArticleSectionContent(
          title: 'Описание',
          paragraphs: [
            'Для этой записи пока нет подробного текста. Ориентируйтесь на краткое описание и полезные материалы справа.',
          ],
        ),
      );
    }

    return sections;
  }

  Widget _detailContent(HelpGuideEntry entry) {
    final sections = _detailSections(entry);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entry.riskNote != null || entry.acceptableNote != null) ...[
          _detailNotes(entry),
          const SizedBox(height: 12),
        ],
        _articleSectionsCard(sections),
      ],
    );
  }

  Widget _articleSectionsCard(List<_ArticleSectionContent> sections) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < sections.length; index++) ...[
            Text(
              sections[index].title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
            ),
            if (sections[index].paragraphs.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final text in sections[index].paragraphs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                        ),
                  ),
                ),
            ],
            if (sections[index].bullets.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final text in sections[index].bullets) _bullet(text),
            ],
            if (index != sections.length - 1) const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }

  Widget _detailNotes(HelpGuideEntry entry) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 640;
        final cards = <Widget>[
          if (entry.riskNote != null)
            _noteCard(
              title: 'Когда это действительно важно',
              text: entry.riskNote!,
              icon: Icons.warning_amber_rounded,
              accent: const Color(0xFFF57C00),
            ),
          if (entry.acceptableNote != null)
            _noteCard(
              title: 'Когда это может быть допустимо',
              text: entry.acceptableNote!,
              icon: Icons.info_outline_rounded,
              accent: const Color(0xFF1976D2),
            ),
        ];

        if (!wide || cards.length == 1) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i != cards.length - 1) const SizedBox(height: 12),
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ],
        );
      },
    );
  }

  Widget _noteCard({
    required String title,
    required String text,
    required IconData icon,
    required Color accent,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GlassCard(
      padding: const EdgeInsets.all(14),
      radius: 22,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                ),
                const SizedBox(height: 6),
                Text(
                  text,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        height: 1.4,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resourcesCard(Map<String, List<HelpGuideResource>> groups) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Полезные материалы',
            subtitle:
                'Ссылки открываются во внешнем браузере и сгруппированы по назначению.',
          ),
          if (groups.isEmpty) ...[
            const SizedBox(height: 10),
            const Text('Для этого гайда пока нет внешних материалов.'),
          ] else ...[
            const SizedBox(height: 10),
            for (final group in groups.entries) ...[
              Text(
                group.key,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              _adaptiveTileGrid<HelpGuideResource>(
                items: group.value,
                itemBuilder: _resourceTile,
                minTileWidth: 280,
                maxColumns: 3,
              ),
              if (group.key != groups.keys.last) const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }

  Widget _resourceTile(HelpGuideResource resource) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openResource(resource),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.open_in_new_rounded,
                  color: scheme.primary,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      resource.title,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${resource.kind} / ${resource.source}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _relatedCard(List<HelpGuideEntry> entries) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Связанные причины',
            subtitle:
                'Здесь собраны соседние темы, которые обычно стоит посмотреть вместе.',
          ),
          const SizedBox(height: 10),
          _adaptiveTileGrid<HelpGuideEntry>(
            items: entries,
            itemBuilder: _relatedTile,
            minTileWidth: 260,
            maxColumns: 3,
          ),
        ],
      ),
    );
  }

  Widget _adaptiveTileGrid<T>({
    required List<T> items,
    required Widget Function(T item) itemBuilder,
    double spacing = 8,
    double minTileWidth = 280,
    int maxColumns = 3,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (items.isEmpty) {
          return const SizedBox.shrink();
        }

        final widthColumns =
            (constraints.maxWidth / minTileWidth).floor().clamp(1, maxColumns);
        final columns =
            widthColumns.clamp(1, items.length.clamp(1, maxColumns));
        final rows = <List<T>>[];

        for (var index = 0; index < items.length; index += columns) {
          final end =
              index + columns < items.length ? index + columns : items.length;
          rows.add(items.sublist(index, end));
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
                        child: itemBuilder(rows[rowIndex][itemIndex]),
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

  Widget _relatedTile(HelpGuideEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openEntry(entry),
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Text(
                    entry.title,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (entry.severity != null)
                    SeverityBadge(entry.severity!, outlined: false),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                entry.listSummary.isEmpty ? entry.summary : entry.listSummary,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openResource(HelpGuideResource resource) async {
    final uri = Uri.tryParse(resource.url);
    if (uri == null) {
      _showMessage('Ссылка у ресурса задана некорректно.');
      return;
    }

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      if (!opened) {
        _showMessage('Не удалось открыть ссылку во внешнем браузере.');
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Не удалось открыть ссылку во внешнем браузере.');
    }
  }

  void _openEntry(HelpGuideEntry entry) {
    setState(() {
      _selectedId = entry.id;
    });
  }

  void _closeEntry() {
    setState(() {
      _selectedId = null;
    });
  }

  HelpGuideEntry? _selectedEntry() {
    final id = _selectedId;
    if (id == null || id.isEmpty) return null;
    return _findById(id);
  }

  HelpGuideEntry? _findById(String id) {
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  bool _containsEntry(String id, List<HelpGuideEntry> entries) {
    for (final entry in entries) {
      if (entry.id == id) return true;
    }
    return false;
  }

  List<HelpGuideEntry> _filteredEntries() {
    final query = _search.text.trim().toLowerCase();
    final out = _entries.where((entry) {
      if (_activeTags.isNotEmpty && !entry.tags.any(_activeTags.contains)) {
        return false;
      }
      if (query.isEmpty) return true;
      return _entrySearchText(entry).contains(query);
    }).toList()
      ..sort(_compareEntries);
    return out;
  }

  String _entrySearchText(HelpGuideEntry entry) {
    final buffer = StringBuffer()
      ..write(entry.id)
      ..write(' ')
      ..write(entry.title)
      ..write(' ')
      ..write(entry.summary)
      ..write(' ')
      ..write(entry.shortSummary)
      ..write(' ')
      ..write(entry.category)
      ..write(' ')
      ..write(entry.tags.join(' '))
      ..write(' ')
      ..write(entry.relatedIds.join(' '))
      ..write(' ')
      ..write(entry.verifySteps.join(' '))
      ..write(' ')
      ..write(entry.lookFor.join(' '))
      ..write(' ')
      ..write(entry.commonCauses.join(' '))
      ..write(' ')
      ..write(entry.riskNote ?? '')
      ..write(' ')
      ..write(entry.acceptableNote ?? '');

    for (final section in entry.sections) {
      buffer
        ..write(' ')
        ..write(section.title)
        ..write(' ')
        ..write(section.body.join(' '));
    }

    for (final resource in entry.resources) {
      buffer
        ..write(' ')
        ..write(resource.title)
        ..write(' ')
        ..write(resource.kind)
        ..write(' ')
        ..write(resource.source)
        ..write(' ')
        ..write(resource.group);
    }

    return buffer.toString().toLowerCase();
  }

  List<String> _collectTags(List<HelpGuideEntry> entries) {
    final out = <String>{};
    for (final entry in entries) {
      out.addAll(entry.tags);
    }
    final list = out.toList()..sort();
    return list;
  }

  List<HelpGuideSection> _visibleSections(HelpGuideEntry entry) {
    if (entry.verifySteps.isEmpty) {
      return entry.sections;
    }
    return entry.sections.where((section) {
      return !_isVerifySection(section.title);
    }).toList();
  }

  bool _isVerifySection(String title) {
    final normalized = title.trim().toLowerCase();
    return normalized.contains('проверить после') ||
        normalized.contains('проверка после') ||
        normalized.contains('после изменения');
  }

  List<HelpGuideEntry> _relatedEntries(HelpGuideEntry entry) {
    final out = <HelpGuideEntry>[];
    for (final id in entry.relatedIds) {
      final related = _findById(id);
      if (related != null && related.id != entry.id) {
        out.add(related);
      }
    }
    return out;
  }

  Map<String, List<HelpGuideResource>> _groupedResources(
    List<HelpGuideResource> resources,
  ) {
    final grouped = <String, List<HelpGuideResource>>{};
    for (final resource in resources) {
      final group = resource.group.trim().isEmpty
          ? 'Дополнительно'
          : resource.group.trim();
      grouped.putIfAbsent(group, () => <HelpGuideResource>[]).add(resource);
    }

    for (final entry in grouped.entries) {
      entry.value.sort((left, right) {
        final priority = left.priority.compareTo(right.priority);
        if (priority != 0) return priority;
        return left.title.compareTo(right.title);
      });
    }

    final orderedKeys = grouped.keys.toList()
      ..sort((left, right) {
        final leftIndex = _resourceGroupOrder.indexOf(left);
        final rightIndex = _resourceGroupOrder.indexOf(right);
        if (leftIndex == -1 && rightIndex == -1) {
          return left.compareTo(right);
        }
        if (leftIndex == -1) return 1;
        if (rightIndex == -1) return -1;
        return leftIndex.compareTo(rightIndex);
      });

    return {
      for (final key in orderedKeys) key: grouped[key]!,
    };
  }

  int _compareEntries(HelpGuideEntry left, HelpGuideEntry right) {
    final rank = _kindRank(left.kind).compareTo(_kindRank(right.kind));
    if (rank != 0) return rank;
    return left.title.compareTo(right.title);
  }

  int _kindRank(HelpGuideKind kind) {
    switch (kind) {
      case HelpGuideKind.guide:
        return 0;
      case HelpGuideKind.vulnerability:
        return 1;
      case HelpGuideKind.diagnostic:
        return 2;
    }
  }

  int _cardColumns(double width) {
    if (width >= 1400) return 4;
    if (width >= 980) return 3;
    if (width >= 700) return 2;
    return 1;
  }

  String _kindLabel(HelpGuideKind kind) {
    switch (kind) {
      case HelpGuideKind.guide:
        return 'Гайд';
      case HelpGuideKind.vulnerability:
        return 'Находка';
      case HelpGuideKind.diagnostic:
        return 'Диагностика';
    }
  }

  Widget _bullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• '),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

class _ArticleSectionContent {
  const _ArticleSectionContent({
    required this.title,
    this.paragraphs = const <String>[],
    this.bullets = const <String>[],
  });

  final String title;
  final List<String> paragraphs;
  final List<String> bullets;
}
