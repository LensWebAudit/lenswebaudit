part of current_task_page;

extension _CurrentTaskPageStateHelpers on _CurrentTaskPageState {
  ScanRecord? _currentRecord(AppState state) {
    if (state.scanId.isNotEmpty) {
      final index = state.history.indexWhere((item) => item.id == state.scanId);
      if (index >= 0) {
        return state.history[index];
      }
    }

    for (final record in state.history) {
      if (record.status == ScanStatus.running ||
          record.status == ScanStatus.queued) {
        return record;
      }
    }

    if (state.history.isNotEmpty) {
      return state.history.first;
    }
    return null;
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

  List<ProgressItem> _filteredEvents(AppState state, String? scanId) {
    final events = <ProgressItem>[];
    for (final item in state.progress) {
      if (scanId == null || scanId.isEmpty) {
        if (_isScanEvent(item, scanId: scanId)) {
          events.add(item);
        }
        continue;
      }
      if (_isScanEvent(item, scanId: scanId)) {
        events.add(item);
      }
    }
    return events.length > 40 ? events.sublist(events.length - 40) : events;
  }

  bool _isScanEvent(ProgressItem item, {required String? scanId}) {
    final type = (item.type ?? '').toLowerCase().trim();
    final step = (item.step ?? '').toLowerCase().trim();

    if (scanId != null && scanId.isNotEmpty) {
      return item.jobId == scanId;
    }

    if (type == 'scan' || type == 'step') {
      return true;
    }

    return type == 'local' && step == 'prepare';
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

  List<_TaskStage> _scanStages() {
    return const [
      _TaskStage(
        'passive-scan',
        'Пассивные проверки',
        0.6,
        hint: 'TLS, заголовки, обход страниц и чувствительные файлы',
      ),
      _TaskStage(
        'active-scan',
        'Активные проверки',
        0.4,
        hint: 'Методы, пути, формы и эвристики XSS или SQLi',
      ),
    ];
  }

  double _progressFromStages(
    List<_TaskStage> stages,
    Map<String, _StageState> states,
  ) {
    var total = 0.0;
    var completed = 0.0;
    for (final stage in stages) {
      total += stage.weight;
      final status = states[stage.key]?.status ?? 'pending';
      completed += stage.weight * _statusProgress(status);
    }
    if (total == 0) {
      return 0;
    }
    return (completed / total).clamp(0, 1);
  }

  Duration? _averageDuration(List<ScanRecord> history) {
    final durations = <Duration>[];
    for (final record in history) {
      final job = record.job;
      final status = (job['status'] as String?)?.toLowerCase().trim() ?? '';
      if (status != 'completed') {
        continue;
      }
      final startedRaw = job['started_utc'] as String?;
      final endedRaw = job['ended_utc'] as String?;
      if (startedRaw == null || endedRaw == null) {
        continue;
      }
      final started = DateTime.tryParse(startedRaw);
      final ended = DateTime.tryParse(endedRaw);
      if (started == null || ended == null) {
        continue;
      }
      final duration = ended.difference(started);
      if (duration.inSeconds > 0) {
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
}
