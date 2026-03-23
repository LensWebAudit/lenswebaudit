part of app_state;

extension AppStateRuntime on AppState {
  Future<bool> ensureServerReady({bool forScan = false}) async {
    if (await checkHealth()) {
      serverStatus = ServerStatus.running;
      serverStatusText = 'Работает';
      _notifyState();
      addLocalProgress(
        step: 'server',
        status: 'completed',
        detail: 'Сервер уже запущен',
      );
      if (!wsConnected) {
        addLocalProgress(
          step: 'ws',
          status: 'running',
          detail: 'Подключаю канал событий',
        );
        connectWebSocket();
        addLocalProgress(
          step: 'ws',
          status: 'completed',
          detail: 'Канал событий подключен',
        );
      }
      return true;
    }

    if (!forScan) {
      final externalReady =
          await _waitForHealth(timeout: const Duration(seconds: 5));
      if (externalReady) {
        serverStatus = ServerStatus.running;
        serverStatusText = 'Работает';
        _notifyState();
        if (!wsConnected) {
          connectWebSocket();
        }
        return true;
      }
    }

    addLocalProgress(
      step: 'server',
      status: 'running',
      detail: 'Запускается сервер Go',
    );
    await startServer();

    final ready = await _waitForHealth();
    addLocalProgress(
      step: 'server',
      status: ready ? 'completed' : 'failed',
      detail: ready ? 'Сервер готов' : 'Сервер не ответил на /health',
    );
    if (ready && !wsConnected) {
      addLocalProgress(
        step: 'ws',
        status: 'running',
        detail: 'Подключаю канал событий',
      );
      connectWebSocket();
      addLocalProgress(
        step: 'ws',
        status: 'completed',
        detail: 'Канал событий подключен',
      );
    }
    return ready;
  }

  Future<void> startServer() async {
    if (serverStatus == ServerStatus.starting ||
        serverStatus == ServerStatus.running) {
      return;
    }

    serverStatus = ServerStatus.starting;
    serverStatusText = 'Запускается';
    addLog('Запуск сервера', source: LogSource.server);
    _notifyState();

    try {
      final executablePath = serverExePath.trim();
      if (executablePath.isEmpty) {
        throw Exception('Путь к серверу не задан');
      }
      await _serverRuntime.start(
        ServerProcessConfig(
          executablePath: executablePath,
          arguments: _buildServerArgs(),
        ),
      );
      serverStatus = ServerStatus.running;
      serverStatusText = 'Работает';
      _notifyState();
      connectWebSocket();
    } catch (error) {
      addLog(
        'Не удалось запустить сервер: $error',
        source: LogSource.server,
        level: LogLevel.error,
      );
      serverStatus = ServerStatus.error;
      serverStatusText = 'Ошибка';
      _notifyState();
    }
  }

  Future<void> stopServer() async {
    serverStatus = ServerStatus.stopped;
    serverStatusText = 'Остановлен';
    addLog(
      'Останавливаю сервер',
      source: LogSource.server,
      level: LogLevel.warn,
    );
    await _serverRuntime.stop();
    _notifyState();
  }

  Future<bool> checkHealth() {
    return _checkServerHealthUseCase.execute(_connection);
  }

  void connectWebSocket() {
    unawaited(_serverRuntime.connect(_wsUri()));
  }

  void disconnectWebSocket() {
    unawaited(_serverRuntime.disconnect());
    _notifyState();
  }

  Future<bool> _waitForHealth({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await checkHealth()) {
        return true;
      }
      await Future.delayed(const Duration(milliseconds: 400));
    }
    return false;
  }

  void _handleRuntimeEvent(RuntimeEvent event) {
    switch (event.kind) {
      case RuntimeEventKind.processStarted:
        return;
      case RuntimeEventKind.processExited:
        final code = event.exitCode ?? -1;
        addLog(
          'Сервер завершился с кодом $code',
          source: LogSource.server,
          level: code == 0 ? LogLevel.info : LogLevel.error,
        );
        if (serverStatus != ServerStatus.stopped) {
          serverStatus = code == 0 ? ServerStatus.stopped : ServerStatus.error;
          serverStatusText = code == 0 ? 'Остановлен' : 'Ошибка';
          _notifyState();
        }
        return;
      case RuntimeEventKind.processOutput:
        _logServerLine(event.message ?? '', isError: event.isError);
        return;
      case RuntimeEventKind.socketConnected:
        addLog('Канал событий подключен', source: LogSource.ws);
        _notifyState();
        return;
      case RuntimeEventKind.socketDisconnected:
        addLog(
          'Канал событий закрыт',
          source: LogSource.ws,
          level: LogLevel.warn,
        );
        _notifyState();
        return;
      case RuntimeEventKind.socketMessage:
        final raw = event.message ?? '';
        final item = _parseProgress(raw);
        progress.add(item);
        _logFromProgress(item);
        _applyWsEvent(raw);
        if (progress.length > 2000) {
          progress.removeRange(0, progress.length - 2000);
        }
        _notifyState();
        return;
      case RuntimeEventKind.socketError:
        addLog(
          'Ошибка канала событий: ${event.error}',
          source: LogSource.ws,
          level: LogLevel.error,
        );
        _notifyState();
        return;
    }
  }

  ProgressItem _parseProgress(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return ProgressItem(
        timestamp: DateTime.now(),
        raw: raw,
        type: data['type'] as String?,
        jobId: data['job_id'] as String?,
        step: data['step'] as String?,
        status: data['status'] as String?,
        detail: data['detail'] as String?,
      );
    } catch (_) {
      return ProgressItem(timestamp: DateTime.now(), raw: raw);
    }
  }

  void _applyWsEvent(String raw) {
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final type = (data['type'] as String?)?.toLowerCase() ?? '';
      switch (type) {
        case 'snapshot':
          final jobs = (data['data'] as Map?)?['jobs'];
          if (jobs is List) {
            _mergeHistoryFromList(jobs);
            _syncScanFromSnapshot(jobs);
          }
          return;
        case 'scan':
          _syncScanFromScanEvent(data);
          return;
        case 'job':
          final job = data['data'];
          if (job is Map) {
            final mapped = job.map((key, value) => MapEntry('$key', value));
            _upsertHistoryFromJob(mapped);
            _syncScanFromJob(mapped);
          }
          return;
        default:
          return;
      }
    } catch (_) {
      return;
    }
  }
}
