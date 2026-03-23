part of app_state;

extension AppStateScan on AppState {
  Future<bool> startScan(String url) async {
    if (_hasActiveScan()) {
      addLog(
        'Уже есть активная проверка. Дождитесь завершения текущей задачи.',
        level: LogLevel.warn,
        source: LogSource.ui,
      );
      return false;
    }

    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      addLog(
        'Нужно указать URL.',
        level: LogLevel.warn,
        source: LogSource.ui,
      );
      scanStatus = ScanStatus.error;
      _notifyState();
      return false;
    }
    if (!UrlValidator.isLikelyUrl(trimmed)) {
      addLog(
        'URL выглядит необычно, но запуск продолжается.',
        level: LogLevel.warn,
        source: LogSource.ui,
      );
    }

    scanStatus = ScanStatus.queued;
    scanUrl = trimmed;
    scanId = '';
    currentJob = null;
    clearProgress();
    addLocalProgress(
      step: 'prepare',
      status: 'running',
      detail: 'Подготовка запуска',
    );
    _notifyState();

    final serverReady = await ensureServerReady(forScan: true);
    if (!serverReady) {
      addLog(
        'Сервер не готов.',
        level: LogLevel.error,
        source: LogSource.server,
      );
      scanStatus = ScanStatus.error;
      addLocalProgress(
        step: 'prepare',
        status: 'failed',
        detail: 'Сервер не готов',
      );
      _notifyState();
      return false;
    }

    addLocalProgress(
      step: 'prepare',
      status: 'completed',
      detail: 'Запуск готов',
    );
    addLog(
      'Отправляю запрос на сканирование',
      level: LogLevel.info,
      source: LogSource.scan,
      data: {'url': trimmed},
    );

    try {
      final data = await _startScanUseCase.execute(
        _connection,
        ScanRequest(
          url: trimmed,
          includeAi: includeAi,
          aiConfig: aiConfig,
          config: scanConfig,
        ),
      );
      if (data == null) {
        addLog(
          'Не удалось запустить сканирование',
          level: LogLevel.error,
          source: LogSource.api,
        );
        scanStatus = ScanStatus.error;
        _notifyState();
        return false;
      }

      final id = (data['id'] as String?)?.trim() ?? '';
      if (id.isEmpty) {
        addLog(
          'Не удалось запустить сканирование: пустой идентификатор',
          level: LogLevel.error,
          source: LogSource.api,
        );
        scanStatus = ScanStatus.error;
        _notifyState();
        return false;
      }

      addLog(
        'Сканирование запущено',
        level: LogLevel.info,
        source: LogSource.scan,
        jobId: id,
      );
      final serverStartedAt = (data['started_utc'] as String?)?.trim() ?? '';
      final serverUrl = (data['url'] as String?)?.trim() ?? '';
      final serverInputUrl = (data['input_url'] as String?)?.trim() ?? '';
      final statusValue =
          (data['status'] as String?)?.toLowerCase().trim() ?? 'running';
      final startedAt = serverStartedAt.isNotEmpty
          ? serverStartedAt
          : DateTime.now().toUtc().toIso8601String();
      currentJob = <String, dynamic>{
        ...data,
        'id': id,
        'status': statusValue,
        'url': serverUrl.isNotEmpty ? serverUrl : trimmed,
        'input_url': serverInputUrl.isNotEmpty ? serverInputUrl : trimmed,
        'started_utc': startedAt,
      };
      scanId = id;
      scanStatus = _statusFromString(statusValue);
      _upsertHistoryFromJob(currentJob!);
      _notifyState();
      _startPolling(id);
      return true;
    } catch (error) {
      addLog(
        'Ошибка запуска сканирования: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
      scanStatus = ScanStatus.error;
      _notifyState();
      return false;
    }
  }

  Future<void> cancelScan(String id) async {
    final targetId = id.trim();
    if (targetId.isEmpty) {
      return;
    }

    try {
      final ok = await _cancelScanUseCase.execute(_connection, targetId);
      if (!ok) {
        addLog(
          'Не удалось остановить проверку',
          level: LogLevel.warn,
          source: LogSource.ui,
          jobId: targetId,
        );
        return;
      }

      final endedAt = DateTime.now().toUtc().toIso8601String();
      scanStatus = ScanStatus.canceled;
      if (targetId == scanId) {
        currentJob = {
          ...?currentJob,
          'id': targetId,
          'status': 'canceled',
          'ended_utc': endedAt,
        };
      }
      _updateHistory(
        targetId,
        ScanStatus.canceled,
        {
          'id': targetId,
          'status': 'canceled',
          'ended_utc': endedAt,
        },
      );
      _poller?.cancel();
      addLog(
        'Проверка остановлена',
        level: LogLevel.info,
        source: LogSource.ui,
        jobId: targetId,
      );
      _notifyState();
      _refreshHistoryAfterTerminalUpdate();
    } catch (error) {
      addLog(
        'Ошибка остановки проверки: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
    }
  }

  Future<void> loadHistory({int limit = 50}) async {
    try {
      if (!await checkHealth()) {
        return;
      }
      final data = await _loadScanHistoryUseCase.execute(
        _connection,
        limit: limit,
      );
      if (data.isEmpty) {
        return;
      }
      _mergeHistoryFromList(data);
      _notifyState();
    } catch (error) {
      addLog(
        'Ошибка загрузки истории: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
    }
  }

  Future<bool> loadDefaultConfig() async {
    try {
      final data = await _loadDefaultScanConfigUseCase.execute(_connection);
      if (data == null) {
        return false;
      }
      scanConfig = ScanConfig.fromJson(data);
      _notifyState();
      return true;
    } catch (error) {
      addLog(
        'Ошибка загрузки конфигурации по умолчанию: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
      return false;
    }
  }

  Future<String?> fetchReport(String id, {String format = 'json'}) async {
    try {
      final data = await _fetchReportUseCase.execute(
        _connection,
        id,
        format: format,
      );
      if (data == null) {
        addLog(
          'Не удалось получить отчет',
          level: LogLevel.error,
          source: LogSource.api,
        );
      }
      return data;
    } catch (error) {
      addLog(
        'Ошибка загрузки отчета: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
      return null;
    }
  }

  Future<void> pollScan(String id) async {
    try {
      final data = await _fetchScanUseCase.execute(_connection, id);
      if (data == null) {
        if (scanId == id) {
          _refreshHistoryAfterTerminalUpdate();
        }
        return;
      }
      currentJob = data;
      final statusValue =
          (data['status'] as String?)?.toLowerCase().trim() ?? '';
      scanStatus = _statusFromString(statusValue);
      _updateHistory(id, scanStatus, data);
      _notifyState();
      if (_isTerminalStatus(scanStatus)) {
        _poller?.cancel();
        _refreshHistoryAfterTerminalUpdate();
      }
    } catch (error) {
      addLog(
        'Ошибка опроса статуса: $error',
        level: LogLevel.error,
        source: LogSource.api,
      );
    }
  }

  void _startPolling(String id) {
    _poller?.cancel();
    _poller = Timer.periodic(const Duration(seconds: 1), (_) async {
      await pollScan(id);
    });
  }

  ScanStatus _statusFromString(String status) {
    switch (status) {
      case 'queued':
        return ScanStatus.queued;
      case 'running':
        return ScanStatus.running;
      case 'completed':
        return ScanStatus.completed;
      case 'failed':
        return ScanStatus.failed;
      case 'canceled':
      case 'cancelled':
        return ScanStatus.canceled;
      default:
        return ScanStatus.error;
    }
  }

  int _statusRank(ScanStatus status) {
    switch (status) {
      case ScanStatus.idle:
        return 0;
      case ScanStatus.queued:
        return 1;
      case ScanStatus.running:
        return 2;
      case ScanStatus.completed:
        return 3;
      case ScanStatus.failed:
        return 4;
      case ScanStatus.error:
        return 5;
      case ScanStatus.canceled:
        return 6;
    }
  }

  bool _isTerminalStatus(ScanStatus status) {
    return status == ScanStatus.completed ||
        status == ScanStatus.failed ||
        status == ScanStatus.error ||
        status == ScanStatus.canceled;
  }

  bool _hasActiveScan() {
    if (scanStatus == ScanStatus.running || scanStatus == ScanStatus.queued) {
      return true;
    }
    if (scanId.isNotEmpty && _isTerminalStatus(scanStatus)) {
      return false;
    }
    return history.any(
      (record) =>
          record.status == ScanStatus.running ||
          record.status == ScanStatus.queued,
    );
  }
}
