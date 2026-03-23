part of app_state;

extension AppStateLogging on AppState {
  void addLog(
    String message, {
    LogLevel level = LogLevel.info,
    LogSource source = LogSource.ui,
    String? jobId,
    Map<String, dynamic>? data,
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;
    logs.add(
      LogEntry(
        timestamp: DateTime.now(),
        level: level,
        source: source,
        message: trimmed,
        jobId: jobId,
        data: data,
      ),
    );
    final latest = logs.last;
    unawaited(_logStore.append(latest));
    if (logs.length > 5000) {
      logs.removeRange(0, logs.length - 5000);
    }
    _notifyState();
  }

  void clearLogs() {
    logs.clear();
    _notifyState();
  }

  String logsToText({bool includeData = false}) {
    final buffer = StringBuffer();
    for (final log in logs) {
      buffer.writeln(
        '[${log.timestamp.toIso8601String()}] ${log.level.name.toUpperCase()} ${log.source.name}: ${log.message}',
      );
      if (includeData && log.data != null && log.data!.isNotEmpty) {
        buffer.writeln('  data: ${jsonEncode(log.data)}');
      }
    }
    return buffer.toString();
  }

  Future<String?> exportLogs({String? path}) {
    return _logStore.exportLogs(logs, path: path);
  }

  void clearProgress() {
    progress.clear();
    _notifyState();
  }

  void addLocalProgress({
    required String step,
    required String status,
    String? detail,
  }) {
    progress.add(
      ProgressItem(
        timestamp: DateTime.now(),
        raw: '',
        type: 'local',
        jobId: scanId.isEmpty ? null : scanId,
        step: step,
        status: status,
        detail: detail,
      ),
    );
    addLog(
      detail == null || detail.trim().isEmpty ? step : detail,
      source: LogSource.system,
      level: _levelFromStatus(status),
      jobId: scanId.isEmpty ? null : scanId,
      data: {'step': step, 'status': status},
    );
    if (progress.length > 2000) {
      progress.removeRange(0, progress.length - 2000);
    }
    _notifyState();
  }

  void _logServerLine(String line, {required bool isError}) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || _shouldIgnoreServerLine(trimmed)) {
      return;
    }
    final lower = trimmed.toLowerCase();
    var level = LogLevel.info;
    if (lower.contains('error') ||
        lower.contains('panic') ||
        lower.contains('fatal') ||
        lower.contains('failed') ||
        lower.contains('exception') ||
        lower.contains('permission denied') ||
        lower.contains('already in use') ||
        lower.contains('listen tcp')) {
      level = LogLevel.error;
    } else if (lower.contains('warn')) {
      level = LogLevel.warn;
    } else if (isError) {
      // Go's standard logger writes normal informational lines to stderr.
      level = LogLevel.info;
    }
    addLog(trimmed, level: level, source: LogSource.server);
  }

  bool _shouldIgnoreServerLine(String line) {
    final lower = line.toLowerCase();
    if (line == '.' || line == '·') return true;
    if (lower.contains('<|im_')) return true;
    const ignorePrefixes = <String>[
      'main: model loaded',
      'main: server is listening on',
      'main: starting the main loop',
      'srv_update_slots: all slots are idle',
    ];
    return ignorePrefixes.any(lower.startsWith);
  }

  void _logFromProgress(ProgressItem item) {
    final type = (item.type ?? '').toLowerCase();
    if (type.isEmpty ||
        type == 'snapshot' ||
        type == 'hello' ||
        type == 'pong' ||
        type == 'job' ||
        type == 'local') {
      return;
    }

    final status = (item.status ?? '').toLowerCase();
    final source = type == 'step' ? _sourceFromStep(item.step) : LogSource.scan;
    addLog(
      _messageFromProgress(item),
      level: _levelFromStatus(status),
      source: type == 'scan' ? LogSource.scan : source,
      jobId: item.jobId,
      data: {
        'type': type,
        if (item.step != null) 'step': item.step,
        if (item.status != null) 'status': item.status,
      },
    );
  }

  LogLevel _levelFromStatus(String? status) {
    switch ((status ?? '').toLowerCase()) {
      case 'failed':
      case 'error':
        return LogLevel.error;
      case 'skipped':
        return LogLevel.warn;
      case 'running':
      case 'queued':
      case 'initialized':
      case 'completed':
      case 'canceled':
        return LogLevel.info;
      default:
        return LogLevel.debug;
    }
  }

  LogSource _sourceFromStep(String? step) {
    switch ((step ?? '').trim()) {
      default:
        return LogSource.scan;
    }
  }

  String _messageFromProgress(ProgressItem item) {
    final detail = (item.detail ?? '').trim();
    if (detail.isNotEmpty) {
      return detail;
    }

    final step = (item.step ?? '').trim();
    if (step.isNotEmpty) {
      return stepLabelForLog(step);
    }

    final type = (item.type ?? '').toLowerCase();
    if (type == 'scan' && item.status != null) {
      return 'Скан: ${scanStatusForLog(item.status!)}';
    }

    return item.raw.isEmpty ? 'Событие' : item.raw;
  }
}
