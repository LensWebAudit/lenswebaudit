part of dashboard_page;

_DashboardStats _buildStats(AppState state) {
  final history = List<ScanRecord>.from(state.history)
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  var running = 0;
  var queued = 0;
  var completed = 0;
  var problemRuns = 0;
  var startedToday = 0;
  var issueTotals = const _IssueCounts();
  final uniqueTargets = <String>{};
  final highPriorityByTarget = <String, int>{};
  final now = DateTime.now();

  for (final record in history) {
    final counts = _countIssues(record.job);
    issueTotals = issueTotals.add(counts);

    switch (record.status) {
      case ScanStatus.running:
        running += 1;
        break;
      case ScanStatus.queued:
        queued += 1;
        break;
      case ScanStatus.completed:
        completed += 1;
        break;
      case ScanStatus.failed:
      case ScanStatus.error:
        problemRuns += 1;
        break;
      case ScanStatus.canceled:
      case ScanStatus.idle:
        break;
    }

    if (_isSameLocalDay(record.startedAt, now)) {
      startedToday += 1;
    }

    final target = record.url.trim();
    if (target.isNotEmpty) {
      uniqueTargets.add(target);
      if (counts.highPriority > 0) {
        highPriorityByTarget[target] =
            (highPriorityByTarget[target] ?? 0) + counts.highPriority;
      }
    }
  }

  final activeRecord = _activeRecord(state, history);
  final activeJob =
      activeRecord == null ? null : (state.currentJob ?? activeRecord.job);
  final activeStartedAt = _startedAt(activeRecord, activeJob);
  final activeEndedAt = _endedAt(activeRecord, activeJob);
  final activeElapsed = activeRecord == null
      ? null
      : _elapsedDuration(activeStartedAt, activeEndedAt, false);
  final averageDuration = _averageDuration(history);
  final progress = activeRecord == null
      ? 0.0
      : _scanProgress(state.progress, activeRecord.id);
  final eta = activeRecord == null
      ? null
      : _estimateEta(
          activeElapsed,
          progress,
          averageDuration,
          state.scanConfig,
        );
  final currentStep = activeRecord == null
      ? null
      : _currentStepLabel(state.progress, activeRecord.id);

  return _DashboardStats(
    reports: history.length,
    running: running,
    queued: queued,
    completed: completed,
    problemRuns: problemRuns,
    startedToday: startedToday,
    uniqueTargets: uniqueTargets.length,
    issueTotals: issueTotals,
    activeRecord: activeRecord,
    activeStartedAt: activeStartedAt,
    activeElapsed: activeElapsed,
    progress: progress,
    eta: eta,
    currentStep: currentStep,
    averageDuration: averageDuration,
    riskiestTarget: _riskiestTarget(highPriorityByTarget),
  );
}

ScanRecord? _activeRecord(AppState state, List<ScanRecord> history) {
  if (state.scanId.isNotEmpty) {
    for (final record in history) {
      if (record.id == state.scanId && _isActiveStatus(record.status)) {
        return record;
      }
    }
  }

  for (final record in history) {
    if (_isActiveStatus(record.status)) {
      return record;
    }
  }
  return null;
}

_IssueCounts _countIssues(Map<String, dynamic> job) {
  final result = job['result'] as Map<String, dynamic>?;
  final raw = result?['issues'];
  if (raw is! List) {
    return const _IssueCounts();
  }

  var high = 0;
  var medium = 0;
  var low = 0;
  var info = 0;

  for (final item in raw) {
    if (item is! Map) {
      continue;
    }
    final severity = _normalizedSeverity(item['severity']);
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

String _normalizedSeverity(Object? value) {
  final severity = (value ?? 'info').toString().toLowerCase().trim();
  // Backward compatibility for old report snapshots.
  return severity == 'critical' ? 'high' : severity;
}

DateTime? _startedAt(ScanRecord? record, Map<String, dynamic>? job) {
  final raw = job?['started_utc'] as String?;
  if (raw != null && raw.isNotEmpty) {
    return DateTime.tryParse(raw);
  }
  final resultStart = (job?['result'] as Map?)?['start_utc']?.toString();
  if (resultStart != null && resultStart.trim().isNotEmpty) {
    return DateTime.tryParse(resultStart.trim());
  }
  return record?.startedAt;
}

DateTime? _endedAt(ScanRecord? record, Map<String, dynamic>? job) {
  DateTime? fromJob(Map<String, dynamic>? source) {
    if (source == null) {
      return null;
    }
    final raw = source['ended_utc'] as String?;
    if (raw != null && raw.isNotEmpty) {
      return DateTime.tryParse(raw);
    }
    final resultEnd = (source['result'] as Map?)?['end_utc']?.toString();
    if (resultEnd != null && resultEnd.trim().isNotEmpty) {
      return DateTime.tryParse(resultEnd.trim());
    }
    return null;
  }

  return fromJob(job) ?? fromJob(record?.job);
}

Duration? _elapsedDuration(
  DateTime? startedAt,
  DateTime? endedAt,
  bool terminal,
) {
  if (startedAt == null) {
    return null;
  }
  if (terminal) {
    if (endedAt == null) {
      return Duration.zero;
    }
    final difference = endedAt.difference(startedAt);
    return difference.isNegative ? Duration.zero : difference;
  }
  return DateTime.now().difference(startedAt);
}

Duration? _durationForRecord(ScanRecord record) {
  final startedAt = _startedAt(record, record.job);
  final endedAt = _endedAt(record, record.job);
  return _elapsedDuration(
    startedAt,
    endedAt,
    _isTerminalStatus(record.status),
  );
}

double _scanProgress(List<ProgressItem> progress, String? scanId) {
  final states = _buildStageStates(_filteredEvents(progress, scanId));
  final value = _progressFromStages(states);
  if (value > 0) {
    return value;
  }
  return 0.18;
}

List<ProgressItem> _filteredEvents(
    List<ProgressItem> progress, String? scanId) {
  final events = <ProgressItem>[];
  for (final item in progress) {
    if (scanId == null || scanId.isEmpty) {
      events.add(item);
      continue;
    }
    if (item.jobId == null || item.jobId!.isEmpty || item.jobId == scanId) {
      events.add(item);
    }
  }
  return events;
}

Map<String, _StageState> _buildStageStates(List<ProgressItem> events) {
  final states = <String, _StageState>{};
  for (final item in events) {
    final key = item.step ?? _fallbackStep(item.type);
    if (key.isEmpty) {
      continue;
    }
    final status = (item.status ?? '').toLowerCase().trim();
    final detail = (item.detail ?? '').trim();
    final next = _StageState(status: status, detail: detail);
    final current = states[key];
    if (current == null ||
        _stageStatusRank(status) >= _stageStatusRank(current.status)) {
      states[key] = next;
    }
  }
  return states;
}

String _fallbackStep(String? type) {
  if (type == null) {
    return '';
  }
  final value = type.toLowerCase();
  return value == 'scan' ? 'scan' : value;
}

double _progressFromStages(Map<String, _StageState> states) {
  const stages = [
    _TaskStage('passive-scan', 0.6),
    _TaskStage('active-scan', 0.4),
  ];

  var total = 0.0;
  var completed = 0.0;
  for (final stage in stages) {
    total += stage.weight;
    final status = states[stage.key]?.status ?? 'pending';
    completed += stage.weight * _eventStatusProgress(status);
  }
  if (total == 0) {
    return 0;
  }
  return (completed / total).clamp(0, 1);
}

double _eventStatusProgress(String status) {
  switch (status) {
    case 'completed':
      return 1;
    case 'running':
      return 0.6;
    case 'queued':
    case 'initialized':
      return 0.15;
    case 'failed':
    case 'canceled':
    case 'skipped':
      return 1;
    case 'pending':
    default:
      return 0;
  }
}

int _stageStatusRank(String status) {
  switch (status) {
    case 'failed':
    case 'canceled':
      return 5;
    case 'completed':
      return 4;
    case 'running':
      return 3;
    case 'queued':
    case 'initialized':
      return 2;
    case 'pending':
    default:
      return 1;
  }
}

String? _currentStepLabel(List<ProgressItem> progress, String? scanId) {
  final events = _filteredEvents(progress, scanId);
  for (final item in events.reversed) {
    final type = (item.type ?? '').toLowerCase().trim();
    final step = (item.step ?? '').toLowerCase().trim();
    if (type == 'snapshot' || type == 'hello' || type == 'pong') {
      continue;
    }
    if (step == 'plan') {
      continue;
    }
    if (step.isNotEmpty) {
      return _stepTitle(step);
    }
    if (type.isNotEmpty) {
      return _stepTitle(type);
    }
  }
  return null;
}

String _stepTitle(String step) {
  switch (step) {
    case 'scan':
      return 'Сканирование';
    case 'plan':
      return 'Планирование';
    case 'passive-scan':
      return 'Пассивные проверки';
    case 'active-scan':
      return 'Активные проверки';
    case 'get_root':
      return 'Проверка доступности';
    case 'tls_info':
      return 'TLS и сертификат';
    case 'crawl':
      return 'Обход страниц';
    case 'check_security_headers':
      return 'Заголовки безопасности';
    case 'check_common_files':
      return 'Чувствительные файлы';
    case 'check_dir_listing':
      return 'Листинг директорий';
    case 'active_checks':
      return 'Активные тесты';
    case 'prepare':
      return 'Подготовка';
    default:
      return step;
  }
}

Duration? _averageDuration(List<ScanRecord> history) {
  final durations = <Duration>[];
  for (final record in history) {
    if (record.status != ScanStatus.completed) {
      continue;
    }
    final duration = _durationForRecord(record);
    if (duration != null && duration.inSeconds > 0) {
      durations.add(duration);
    }
  }

  if (durations.isEmpty) {
    return null;
  }

  final totalMs = durations.fold<int>(
    0,
    (sum, duration) => sum + duration.inMilliseconds,
  );
  return Duration(milliseconds: (totalMs / durations.length).round());
}

Duration? _estimateEta(
  Duration? elapsed,
  double progress,
  Duration? averageDuration,
  ScanConfig config,
) {
  if (elapsed == null || elapsed.inSeconds <= 0) {
    return null;
  }
  if (averageDuration != null && averageDuration.inSeconds > 5) {
    final remaining = averageDuration - elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }
  if (progress > 0.05) {
    final totalMs = (elapsed.inMilliseconds / progress).round();
    final total = Duration(milliseconds: totalMs);
    final remaining = total - elapsed;
    return remaining.isNegative ? Duration.zero : remaining;
  }
  final fallback = _estimateTotalFromConfig(config);
  final remaining = fallback - elapsed;
  return remaining.isNegative ? Duration.zero : remaining;
}

Duration _estimateTotalFromConfig(ScanConfig config) {
  final crawl = config.maxPages.clamp(1, 200) * 0.25;
  final activePerRequest =
      config.active.rateLimitMs > 0 ? config.active.rateLimitMs / 1000 : 0.2;
  final activeRequests =
      config.active.enabled ? config.active.maxRequests.clamp(0, 200) : 0;
  final active = activeRequests * activePerRequest;
  final totalSeconds = (4.0 + crawl + active).clamp(3, 600);
  return Duration(milliseconds: (totalSeconds * 1000).round());
}

_RiskTarget? _riskiestTarget(Map<String, int> highPriorityByTarget) {
  String? target;
  var issues = 0;

  for (final entry in highPriorityByTarget.entries) {
    if (entry.value > issues) {
      target = entry.key;
      issues = entry.value;
    }
  }

  if (target == null || issues <= 0) {
    return null;
  }
  return _RiskTarget(target: target, highPriority: issues);
}

String _formatTime(DateTime time) {
  final local = time.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String _formatDuration(Duration? duration) {
  if (duration == null) {
    return '—';
  }
  final seconds = duration.inSeconds;
  if (seconds <= 0) {
    return '0 с';
  }
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;
  final remainingSeconds = seconds % 60;
  if (hours > 0) {
    return '$hours ч $minutes м';
  }
  if (minutes > 0) {
    return '$minutes м $remainingSeconds с';
  }
  return '$remainingSeconds с';
}

String _statusLabel(ScanStatus? status) {
  switch (status) {
    case ScanStatus.completed:
      return 'Завершено';
    case ScanStatus.running:
      return 'В работе';
    case ScanStatus.failed:
    case ScanStatus.error:
      return 'Ошибка';
    case ScanStatus.queued:
      return 'В очереди';
    case ScanStatus.canceled:
      return 'Остановлено';
    case ScanStatus.idle:
    case null:
      return 'Ожидание';
  }
}

double _statusProgress(ScanStatus? status) {
  switch (status) {
    case ScanStatus.completed:
      return 1;
    case ScanStatus.running:
      return 0.6;
    case ScanStatus.queued:
      return 0.15;
    case ScanStatus.failed:
    case ScanStatus.error:
    case ScanStatus.canceled:
      return 1;
    case ScanStatus.idle:
    case null:
      return 0;
  }
}

bool _isActiveStatus(ScanStatus status) {
  return status == ScanStatus.running || status == ScanStatus.queued;
}

bool _isTerminalStatus(ScanStatus status) {
  return status == ScanStatus.completed ||
      status == ScanStatus.failed ||
      status == ScanStatus.error ||
      status == ScanStatus.canceled;
}

bool _isSameLocalDay(DateTime a, DateTime b) {
  final left = a.toLocal();
  final right = b.toLocal();
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

class _DashboardStats {
  const _DashboardStats({
    required this.reports,
    required this.running,
    required this.queued,
    required this.completed,
    required this.problemRuns,
    required this.startedToday,
    required this.uniqueTargets,
    required this.issueTotals,
    required this.activeRecord,
    required this.activeStartedAt,
    required this.activeElapsed,
    required this.progress,
    required this.eta,
    required this.currentStep,
    required this.averageDuration,
    required this.riskiestTarget,
  });

  final int reports;
  final int running;
  final int queued;
  final int completed;
  final int problemRuns;
  final int startedToday;
  final int uniqueTargets;
  final _IssueCounts issueTotals;
  final ScanRecord? activeRecord;
  final DateTime? activeStartedAt;
  final Duration? activeElapsed;
  final double progress;
  final Duration? eta;
  final String? currentStep;
  final Duration? averageDuration;
  final _RiskTarget? riskiestTarget;

  bool get hasActiveScan => activeRecord != null;
}

class _RiskTarget {
  const _RiskTarget({
    required this.target,
    required this.highPriority,
  });

  final String target;
  final int highPriority;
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
  int get highPriority => high;

  _IssueCounts add(_IssueCounts other) {
    return _IssueCounts(
      high: high + other.high,
      medium: medium + other.medium,
      low: low + other.low,
      info: info + other.info,
    );
  }
}

class _StageState {
  const _StageState({
    required this.status,
    required this.detail,
  });

  final String status;
  final String detail;
}

class _TaskStage {
  const _TaskStage(this.key, this.weight);

  final String key;
  final double weight;
}
