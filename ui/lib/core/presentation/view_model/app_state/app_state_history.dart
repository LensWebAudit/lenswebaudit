part of app_state;

extension _AppStateHistory on AppState {
  void _mergeHistoryFromList(List jobs) {
    final parsed = <ScanRecord>[];
    for (final item in jobs) {
      if (item is! Map) continue;
      final job = item.map((key, value) => MapEntry('$key', value));
      final record = _recordFromJob(job);
      if (record != null) {
        parsed.add(record);
      }
    }

    if (parsed.isEmpty) {
      return;
    }

    parsed.sort((left, right) => right.startedAt.compareTo(left.startedAt));
    history
      ..clear()
      ..addAll(parsed);
  }

  void _upsertHistoryFromJob(Map<String, dynamic> job) {
    final record = _recordFromJob(job);
    if (record == null) {
      return;
    }
    final index = history.indexWhere((item) => item.id == record.id);
    if (index >= 0) {
      history[index] = record;
    } else {
      history.insert(0, record);
    }
  }

  void _syncScanFromJob(Map<String, dynamic> job) {
    final id = (job['id'] as String?)?.trim() ?? '';
    final statusValue = (job['status'] as String?)?.toLowerCase().trim() ?? '';
    if (id.isEmpty || statusValue.isEmpty) {
      return;
    }
    if (scanId.isNotEmpty && scanId != id) {
      return;
    }

    scanId = id;
    scanStatus = _statusFromString(statusValue);
    currentJob = job;
    if (_isTerminalStatus(scanStatus)) {
      _poller?.cancel();
      _refreshHistoryAfterTerminalUpdate();
    }
  }

  void _syncScanFromSnapshot(List jobs) {
    if (jobs.isEmpty) {
      return;
    }

    if (scanId.isNotEmpty) {
      for (final item in jobs) {
        if (item is! Map) continue;
        final job = item.map((key, value) => MapEntry('$key', value));
        final id = (job['id'] as String?)?.trim() ?? '';
        if (id == scanId) {
          _syncScanFromJob(job);
          return;
        }
      }
    }

    for (final item in jobs) {
      if (item is! Map) continue;
      final job = item.map((key, value) => MapEntry('$key', value));
      final statusValue =
          (job['status'] as String?)?.toLowerCase().trim() ?? '';
      if (statusValue == 'running' || statusValue == 'queued') {
        _syncScanFromJob(job);
        return;
      }
    }
  }

  void _syncScanFromScanEvent(Map<String, dynamic> data) {
    final id = (data['job_id'] as String?)?.trim() ?? '';
    final statusValue = (data['status'] as String?)?.toLowerCase().trim() ?? '';
    if (id.isEmpty || statusValue.isEmpty) {
      return;
    }
    if (scanId.isNotEmpty && scanId != id) {
      return;
    }

    final nextStatus = _statusFromString(statusValue);
    scanId = id;
    scanStatus = nextStatus;

    if (currentJob == null || (currentJob?['id'] as String?)?.trim() == id) {
      final update = <String, dynamic>{
        ...?currentJob,
        'id': id,
        'status': statusValue,
      };
      if (_isTerminalStatus(nextStatus)) {
        update['ended_utc'] = DateTime.now().toUtc().toIso8601String();
      }
      currentJob = update;
    }

    if (_isTerminalStatus(nextStatus)) {
      _poller?.cancel();
      _refreshHistoryAfterTerminalUpdate();
    }

    final index = history.indexWhere((item) => item.id == id);
    if (index >= 0) {
      final existing = history[index];
      if (_statusRank(nextStatus) >= _statusRank(existing.status)) {
        _updateHistory(
          id,
          nextStatus,
          {
            ...existing.job,
            'id': id,
            'status': statusValue,
            if (_isTerminalStatus(nextStatus))
              'ended_utc': DateTime.now().toUtc().toIso8601String(),
          },
        );
      }
      return;
    }

    _updateHistory(
      id,
      nextStatus,
      {
        'id': id,
        'status': statusValue,
        if (_isTerminalStatus(nextStatus))
          'ended_utc': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  void _updateHistory(String id, ScanStatus status, Map<String, dynamic> job) {
    final index = history.indexWhere((item) => item.id == id);
    if (index < 0) {
      final record = _recordFromJob(job);
      if (record != null) {
        history.insert(0, record);
      }
      return;
    }

    final old = history[index];
    history[index] = ScanRecord(
      id: old.id,
      url: old.url,
      startedAt: old.startedAt,
      status: status,
      job: job,
    );
  }

  ScanRecord? _recordFromJob(Map<String, dynamic> job) {
    final id = (job['id'] as String?)?.trim() ?? '';
    if (id.isEmpty) {
      return null;
    }

    final url = (job['url'] as String?) ??
        (job['input_url'] as String?) ??
        (job['result'] as Map?)?['input_url']?.toString() ??
        '';
    final startedAt =
        _parseDate(job['started_utc'] as String?) ?? DateTime.now();
    final statusValue = (job['status'] as String?)?.toLowerCase().trim() ?? '';

    return ScanRecord(
      id: id,
      url: url,
      startedAt: startedAt,
      status: _statusFromString(statusValue),
      job: job,
    );
  }

  DateTime? _parseDate(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return DateTime.parse(raw);
    } catch (_) {
      return null;
    }
  }

  void _refreshHistoryAfterTerminalUpdate() {
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 350),
        () async => loadHistory(),
      ),
    );
  }
}
