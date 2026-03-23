import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/domain/router/app_routes.dart';
import '../../../../core/presentation/page/app_shell/app_nav_scope.dart';
import '../../../../core/presentation/view_model/app_state.dart';
import '../../../../core/presentation/widget/common.dart';
import '../../../scan/domain/entity/scan_models.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  ScanRecord? _selected;
  Map<String, dynamic>? _report;
  bool _loading = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);
    final history = state.history.where(_isReportRecord).toList()
      ..sort((left, right) => right.startedAt.compareTo(left.startedAt));

    return Column(
      children: [
        _selected == null
            ? _listCard(state, history)
            : _reportCard(state, _selected!),
      ],
    );
  }

  Widget _listCard(AppState state, List<ScanRecord> history) {
    const spacing = 12.0;
    return SizedBox(
      width: double.infinity,
      child: GlassCard(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final contentWidth = constraints.maxWidth;
            final columns = _columnsForWidth(contentWidth);
            final cardWidth = columns <= 1
                ? contentWidth
                : (contentWidth - spacing * (columns - 1)) / columns;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                  title: 'Список отчётов',
                  subtitle:
                      'Откройте карточку запуска, чтобы посмотреть основной отчёт и дополнительную аналитическую сводку.',
                ),
                const SizedBox(height: 12),
                if (history.isEmpty)
                  const Text(
                    'Готовых отчётов пока нет. Завершённые проверки появятся здесь автоматически.',
                  )
                else
                  Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: history
                        .map(
                          (record) => SizedBox(
                            width: cardWidth,
                            child: _historyItem(state, record),
                          ),
                        )
                        .toList(),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _historyItem(AppState state, ScanRecord record) {
    final counts = _countIssues(record.job);
    final total = counts.total;
    final duration = _durationLabel(record);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openReport(state, record),
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(24),
            border:
                Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.url.isEmpty ? 'Скан ${record.id}' : record.url,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                _formatDate(record.startedAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Spacer(),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _countBadge('high', counts.high),
                  _countBadge('medium', counts.medium),
                  if (counts.low > 0) _countBadge('low', counts.low),
                  if (counts.info > 0) _countBadge('info', counts.info),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Идентификатор: ${record.id}',
                      style: Theme.of(context).textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Text(
                    'Длительность: $duration',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Статус: ${_statusLabel(record.status)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Text(
                    'Всего: $total',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _reportCard(AppState state, ScanRecord record) {
    final scheme = Theme.of(context).colorScheme;
    final report = _report;
    final score = _numFrom(report?['score']);
    final protection = _stringFrom(report?['protection_level']);
    final summary = _stringFrom(report?['summary']);
    final generated = _stringFrom(report?['generated_utc']);
    final mode = _stringFrom(report?['mode']);
    final severity = _severityFromReport(report?['severity_count']);
    final priorities = _listOfMap(report?['top_priorities']);
    final notes = _listOfStrings(report?['notes']);
    final evidence = _evidenceItems(context, state, record);

    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: record.url.isEmpty ? 'Скан ${record.id}' : record.url,
            subtitle: 'Идентификатор: ${record.id}',
            trailing: GhostButton(
              onPressed: _loading ? null : _closeReport,
              child: const Text('К списку'),
            ),
          ),
          const SizedBox(height: 14),
          InfoBanner(
            icon: Icons.analytics_outlined,
            title: 'Аналитическая сводка',
            message:
                'Основной отчёт проекта формируется в text, HTML и JSON. Ниже показывается дополнительная локальная сводка по завершённому запуску.',
            accent: scheme.primary,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Pill(
                background: scheme.primary.withValues(alpha: 0.12),
                child: Text('Статус: ${_statusLabel(record.status)}'),
              ),
              Pill(child: Text('Дата: ${_formatDate(record.startedAt)}')),
              Pill(child: Text('Длительность: ${_durationLabel(record)}')),
              if (generated.isNotEmpty)
                Pill(child: Text('Сформирован: ${_formatUtc(generated)}')),
            ],
          ),
          if (!_loading && report != null) ...[
            const SizedBox(height: 12),
            UniformWrapGrid(
              minItemWidth: 210,
              maxColumns: 3,
              children: [
                GhostButton(
                  onPressed: () => _copyBaseReport(
                    state,
                    record,
                    format: 'text',
                    successMessage: 'Text-отчёт скопирован',
                    errorMessage: 'Не удалось получить text-отчёт',
                  ),
                  child: const Text('Скопировать text'),
                ),
                GhostButton(
                  onPressed: () => _copyBaseReport(
                    state,
                    record,
                    format: 'json',
                    successMessage: 'JSON-отчёт скопирован',
                    errorMessage: 'Не удалось получить JSON-отчёт',
                  ),
                  child: const Text('Скопировать JSON'),
                ),
                GhostButton(
                  onPressed: () => _copyBaseReport(
                    state,
                    record,
                    format: 'html',
                    successMessage: 'HTML-отчёт скопирован',
                    errorMessage: 'Не удалось получить HTML-отчёт',
                  ),
                  child: const Text('Скопировать HTML'),
                ),
                GhostButton(
                  onPressed: () => _copyAiSummary(state, record),
                  child: const Text('Скопировать сводку'),
                ),
                GhostButton(
                  onPressed: _copyAiJson,
                  child: const Text('Скопировать аналитику JSON'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (_loading)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('Формируем локальный отчёт...'),
                SizedBox(height: 8),
                ProgressBar(value: 0.6),
              ],
            )
          else if (_error != null)
            Text(
              _error!,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.error,
                  ),
            )
          else if (report == null)
            const Text('Отчёт пока недоступен.')
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 780;
                    final cards = [
                      _metricCard(
                        title: 'Оценка',
                        value: score > 0 ? '$score/100' : '—',
                        subtitle: protection.isEmpty
                            ? 'Уровень не задан'
                            : protection,
                      ),
                      _metricCard(
                        title: 'Режим',
                        value: mode.isEmpty ? '—' : mode,
                        subtitle: 'Дополнительная сводка',
                      ),
                      _metricCard(
                        title: 'Риски',
                        value: _severityTotal(severity).toString(),
                        subtitle: 'Всего находок',
                      ),
                    ];

                    if (!wide) {
                      return Column(
                        children: [
                          for (final card in cards) ...[
                            card,
                            if (card != cards.last) const SizedBox(height: 12),
                          ],
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: cards[0]),
                        const SizedBox(width: 12),
                        Expanded(child: cards[1]),
                        const SizedBox(width: 12),
                        Expanded(child: cards[2]),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SoftCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Краткий вывод',
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                        ),
                        const SizedBox(height: 6),
                        Text(summary.isEmpty ? 'Нет данных' : summary),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            _severityPill('high', severity['high'] ?? 0),
                            _severityPill('medium', severity['medium'] ?? 0),
                            _severityPill('low', severity['low'] ?? 0),
                            _severityPill('info', severity['info'] ?? 0),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (evidence.isNotEmpty) ...[
                  _sectionCard(
                    title: 'Находки (${evidence.length})',
                    children: [
                      Text(
                        'Каждая карточка открывает гайд по конкретной причине в разделе справки.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      ...evidence,
                    ],
                  ),
                ],
                if (priorities.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _sectionCard(
                    title: 'Приоритетные группы',
                    children: _priorityItems(priorities),
                  ),
                ],
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _sectionCard(
                    title: 'Примечания',
                    children: notes.map(_bullet).toList(),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  bool _isReportRecord(ScanRecord record) {
    if (record.status == ScanStatus.completed) {
      return true;
    }
    return record.job['result'] != null;
  }

  Widget _countBadge(String level, int value) {
    return Pill(
      background: Colors.transparent,
      outlined: false,
      padding: EdgeInsets.zero,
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

  Widget _metricCard({
    required String title,
    required String value,
    required String subtitle,
  }) {
    return SizedBox(
      width: double.infinity,
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return SizedBox(
      width: double.infinity,
      child: SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 8),
            if (children.isEmpty)
              Text('Нет данных', style: Theme.of(context).textTheme.bodySmall)
            else
              ...children,
          ],
        ),
      ),
    );
  }

  Widget _severityPill(String level, int value) {
    return Pill(
      background: Colors.transparent,
      outlined: false,
      padding: EdgeInsets.zero,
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

  Widget _bullet(String text) {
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

  List<Widget> _priorityItems(List<Map<String, dynamic>> priorities) {
    return priorities.map((item) {
      final category = _stringFrom(item['category']);
      final risk = _numFrom(item['risk_score']);
      final sev = _severityFromReport(item['severity_count']);
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              category.isEmpty ? 'Без категории' : category,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Pill(child: Text('Риск: $risk')),
                if (sev.isNotEmpty)
                  Pill(
                    child: Text(
                      'Выс.: ${sev['high'] ?? 0} · Сред.: ${sev['medium'] ?? 0} · Низк.: ${sev['low'] ?? 0} · Инфо: ${sev['info'] ?? 0}',
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _evidenceItems(
    BuildContext context,
    AppState state,
    ScanRecord record,
  ) {
    final issues = _issuesFromJob(record.job);
    final scheme = Theme.of(context).colorScheme;
    return issues.map((issue) {
      final code = _stringFrom(issue['code']);
      final title = _stringFrom(issue['title']);
      final description = _stringFrom(issue['description']);
      final recommendation = _stringFrom(issue['recommendation']);
      final severity = _normalizedSeverity(issue['severity']);
      final evidence = _evidenceMap(issue['evidence']);
      final canOpenGuide = code.isNotEmpty;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: canOpenGuide ? () => _openGuide(context, state, code) : null,
            borderRadius: BorderRadius.circular(22),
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
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SeverityBadge(severity, outlined: false),
                            Text(
                              title.isEmpty
                                  ? (code.isEmpty ? 'Находка' : code)
                                  : title,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            if (code.isNotEmpty)
                              Pill(
                                background: scheme.surface,
                                child: Text(code),
                              ),
                          ],
                        ),
                      ),
                      if (canOpenGuide)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Открыть гайд',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                          ],
                        ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(description),
                  ],
                  if (recommendation.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      recommendation,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  if (evidence.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...evidence.entries.map(
                      (entry) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '${entry.key}: ${entry.value}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  void _openGuide(BuildContext context, AppState state, String code) {
    final guideId = code.trim();
    if (guideId.isEmpty) return;
    state.setFaqFocus(guideId);
    AppNavScope.of(context).setPage(AppRoutes.help);
  }

  Future<void> _openReport(AppState state, ScanRecord record) async {
    setState(() {
      _selected = record;
      _loading = true;
      _error = null;
      _report = null;
    });
    final raw = await state.fetchReport(record.id, format: 'ai_json');
    if (!mounted) return;
    if (raw == null) {
      setState(() {
        _loading = false;
        _error = 'Отчёт не получен';
      });
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        setState(() {
          _report = decoded.map((k, v) => MapEntry('$k', v));
          _loading = false;
        });
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Не удалось разобрать отчёт';
      });
    } catch (_) {
      setState(() {
        _loading = false;
        _error = 'Не удалось разобрать отчёт';
      });
    }
  }

  Future<void> _copyAiSummary(AppState state, ScanRecord record) async {
    final raw = await state.fetchReport(record.id, format: 'ai_text');
    if (!mounted) return;
    if (raw == null || raw.trim().isEmpty) {
      _showMessage('Не удалось получить аналитическую сводку');
      return;
    }
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    _showMessage('Аналитическая сводка скопирована');
  }

  Future<void> _copyBaseReport(
    AppState state,
    ScanRecord record, {
    required String format,
    required String successMessage,
    required String errorMessage,
  }) async {
    final raw = await state.fetchReport(record.id, format: format);
    if (!mounted) return;
    if (raw == null || raw.trim().isEmpty) {
      _showMessage(errorMessage);
      return;
    }
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    _showMessage(successMessage);
  }

  Future<void> _copyAiJson() async {
    final report = _report;
    if (report == null) {
      _showMessage('Аналитика JSON пока недоступна');
      return;
    }
    final encoded = const JsonEncoder.withIndent('  ').convert(report);
    await Clipboard.setData(ClipboardData(text: encoded));
    if (!mounted) return;
    _showMessage('Аналитика JSON скопирована');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _closeReport() {
    setState(() {
      _selected = null;
      _report = null;
      _error = null;
      _loading = false;
    });
  }

  String _stringFrom(Object? value) {
    return value == null ? '' : value.toString().trim();
  }

  int _numFrom(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  Map<String, int> _severityFromReport(Object? value) {
    if (value is! Map) return {};
    final out = <String, int>{};
    for (final entry in value.entries) {
      final key = '${entry.key}'.toLowerCase();
      final count = _numFrom(entry.value);
      if (key == 'critical') {
        // Backward compatibility for old report snapshots.
        out['high'] = (out['high'] ?? 0) + count;
        continue;
      }
      out[key] = (out[key] ?? 0) + count;
    }
    return out;
  }

  Map<String, String> _evidenceMap(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final key = _stringFrom(entry.key);
      final value = _evidenceValue(entry.value);
      if (key.isEmpty || value.isEmpty) {
        continue;
      }
      out[key] = value;
    }
    return out;
  }

  String _evidenceValue(Object? value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is num || value is bool) return '$value';
    if (value is List) {
      return value
          .map(_evidenceValue)
          .where((item) => item.isNotEmpty)
          .join(', ');
    }
    if (value is Map) {
      return value.entries
          .map((entry) => '${entry.key}=${_evidenceValue(entry.value)}')
          .where((item) => !item.endsWith('='))
          .join(', ');
    }
    return value.toString().trim();
  }

  String _normalizedSeverity(Object? value) {
    final severity = _stringFrom(value).toLowerCase();
    // Backward compatibility for old report snapshots.
    return severity == 'critical' ? 'high' : severity;
  }

  int _severityTotal(Map<String, int> sev) {
    return sev.values.fold(0, (a, b) => a + b);
  }

  List<Map<String, dynamic>> _listOfMap(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => m.map((k, v) => MapEntry('$k', v)))
        .toList();
  }

  List<String> _listOfStrings(Object? raw) {
    if (raw is! List) return const [];
    return raw.map((e) => e.toString()).toList();
  }

  String _formatUtc(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    return _formatDate(parsed);
  }

  _IssueCounts _countIssues(Map<String, dynamic> job) {
    final issues = _issuesFromJob(job);
    int high = 0;
    int medium = 0;
    int low = 0;
    int info = 0;
    for (final issue in issues) {
      final severity = _normalizedSeverity(issue['severity'] ?? 'info');
      switch (severity) {
        case 'high':
          high += 1;
          break;
        case 'medium':
          medium += 1;
          break;
        case 'low':
          low += 1;
          break;
        default:
          info += 1;
      }
    }
    return _IssueCounts(
      high: high,
      medium: medium,
      low: low,
      info: info,
    );
  }

  List<Map<String, dynamic>> _issuesFromJob(Map<String, dynamic> job) {
    final result = job['result'] as Map<String, dynamic>?;
    final raw = result?['issues'];
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((m) => m.map((k, v) => MapEntry('$k', v)))
        .toList();
  }

  String _formatDate(DateTime date) {
    final d = date.toLocal();
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _statusLabel(ScanStatus status) {
    switch (status) {
      case ScanStatus.completed:
        return 'Готово';
      case ScanStatus.running:
        return 'В работе';
      case ScanStatus.failed:
      case ScanStatus.error:
        return 'Ошибка';
      case ScanStatus.canceled:
        return 'Остановлено';
      case ScanStatus.queued:
        return 'В очереди';
      case ScanStatus.idle:
        return 'Ожидание';
    }
  }

  int _columnsForWidth(double width) {
    if (width >= 1160) return 4;
    if (width >= 744) return 3;
    if (width >= 500) return 2;
    return 1;
  }

  String _durationLabel(ScanRecord record) {
    DateTime? parseUtc(Object? raw) {
      if (raw == null) return null;
      final text = raw.toString().trim();
      if (text.isEmpty) return null;
      return DateTime.tryParse(text);
    }

    final job = record.job;
    final started = parseUtc(job['started_utc']) ?? record.startedAt;
    final ended = parseUtc(job['ended_utc']) ??
        parseUtc((job['result'] as Map?)?['end_utc']);
    if (record.status == ScanStatus.queued) {
      return '—';
    }
    final end =
        ended ?? (record.status == ScanStatus.running ? DateTime.now() : null);
    if (end == null) return '—';
    final d = end.difference(started);
    final totalSec = d.inSeconds;
    if (totalSec <= 0) return '0 с';
    final min = totalSec ~/ 60;
    final sec = totalSec % 60;
    if (min <= 0) return '$sec с';
    return '$min м $sec с';
  }
}

class _IssueCounts {
  const _IssueCounts({
    this.high = 0,
    this.medium = 0,
    this.low = 0,
    this.info = 0,
  });

  final int high;
  final int medium;
  final int low;
  final int info;

  int get total => high + medium + low + info;
}
