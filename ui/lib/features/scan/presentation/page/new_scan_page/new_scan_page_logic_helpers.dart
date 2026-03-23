part of new_scan_page;

extension _NewScanPageLogicHelpers on _NewScanPageState {
  bool _canNext() {
    if (_step == 1) {
      return _targetError() == null;
    }
    return true;
  }

  void _applyProfileToState(AppState state) {
    state.setIncludeAi(false);
    state.setScanConfig(_effectiveConfig(state));
  }

  Future<void> _startConfiguredScan(
    AppState state, {
    String? profileOverride,
  }) async {
    if (_targetError() != null) {
      return;
    }

    if (profileOverride != null && _profile != profileOverride) {
      _updateView(() {
        _profile = profileOverride;
        _profilePickedManually = true;
      });
    }

    _applyProfileToState(state);
    AppNavScope.of(context).setPage(AppRoutes.scan);
    final started = await state.startScan(_launchUrl());
    if (!mounted) {
      return;
    }
    if (started) {
      state.setDraftUrl('');
      AppNavScope.of(context).setPage(AppRoutes.scan);
    }
  }

  String _launchUrl() => _normalizedTargetUrl();

  ScanConfig _effectiveConfig(AppState state) {
    final boundProfile = _matchedBoundProfile(state);
    if (boundProfile != null && !_profilePickedManually) {
      return boundProfile.config;
    }
    return _profileConfig(state);
  }

  ScanConfig _profileConfig(AppState state) {
    return presetConfig(_profile, current: state.scanConfig);
  }

  SavedScanProfile? _matchedBoundProfile(AppState state) {
    return state.scanProfileForTarget(_launchUrl());
  }

  bool _usesBoundProfile(AppState state) {
    return !_profilePickedManually && _matchedBoundProfile(state) != null;
  }

  void _pickProfile(String key) {
    _updateView(() {
      _profile = key;
      _profilePickedManually = true;
    });
  }

  void _useBoundProfile() {
    _updateView(() {
      _profilePickedManually = false;
      _profile = 'standard';
    });
  }

  String _profileLabel(AppState state) {
    final boundProfile = _matchedBoundProfile(state);
    if (boundProfile != null && !_profilePickedManually) {
      return boundProfile.name;
    }
    for (final preset in scanConfigPresets) {
      if (preset.key == _profile) {
        return preset.label;
      }
    }
    return 'Стандартный';
  }

  String _profileAudience(AppState state) {
    final boundProfile = _matchedBoundProfile(state);
    if (boundProfile != null && !_profilePickedManually) {
      if (boundProfile.note.trim().isNotEmpty) {
        return boundProfile.note.trim();
      }
      return 'Сохранённый профиль для этой цели будет применён автоматически.';
    }
    for (final preset in scanConfigPresets) {
      if (preset.key == _profile) {
        return preset.audience;
      }
    }
    return 'Стандартный профиль из настроек.';
  }

  String _profileLoadHint(AppState state, ScanConfig config) {
    final forecast = scanConfigForecast(config);
    final prefix = _usesBoundProfile(state)
        ? 'Для этой цели найден связанный профиль.'
        : 'Сейчас выбран пресет "${_profileLabel(state)}".';
    return '$prefix ${forecast.summary} Оценка времени: ${forecast.durationLabel}.';
  }

  String _stepCaption(AppState state, int index) {
    switch (index) {
      case 1:
        final error = _targetError();
        if (error != null) {
          return 'Нужна цель';
        }
        return 'Цель готова';
      case 2:
        return _profileLabel(state);
      case 3:
        return _targetError() == null ? 'Можно запускать' : 'Ожидает цель';
      default:
        return '';
    }
  }

  Color _stepAccent(BuildContext context, int index) {
    final scheme = Theme.of(context).colorScheme;
    if (_step == index) {
      return scheme.primary;
    }
    if (index == 1 && _targetError() != null) {
      return scheme.error;
    }
    return scheme.onSurfaceVariant;
  }

  Uri? _parsedTargetUri() {
    final normalized = _normalizedTargetUrl();
    if (normalized.isEmpty) {
      return null;
    }
    return Uri.tryParse(normalized);
  }

  String _normalizedTargetUrl() {
    final raw = _url.text.trim();
    if (raw.isEmpty) {
      return '';
    }
    if (raw.contains('://')) {
      return raw;
    }
    return 'https://$raw';
  }

  String? _targetError() {
    final raw = _url.text.trim();
    if (raw.isEmpty) {
      return 'Укажите URL цели.';
    }
    if (!UrlValidator.isLikelyUrl(raw)) {
      return 'Нужен корректный URL с доменом или IP.';
    }
    final uri = _parsedTargetUri();
    if (uri == null || uri.host.trim().isEmpty) {
      return 'Не удалось определить хост цели.';
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      return 'Поддерживаются только http и https.';
    }
    return null;
  }

  List<String> _targetWarnings() {
    final uri = _parsedTargetUri();
    if (uri == null) {
      return const [];
    }

    final warnings = <String>[];
    if (uri.scheme.toLowerCase() == 'http') {
      warnings.add('Цель использует HTTP: TLS-проверки будут ограничены.');
    }
    if (_isLocalOrPrivateHost(uri.host)) {
      warnings.add(
          'Цель выглядит локальной или внутренней. Проверьте доступность из текущей среды.');
    }
    if (uri.fragment.trim().isNotEmpty) {
      warnings
          .add('Фрагмент URL не отправляется на сервер и не влияет на аудит.');
    }
    return warnings;
  }

  bool _isLocalOrPrivateHost(String host) {
    final value = host.trim().toLowerCase();
    if (value == 'localhost' || value == '::1') {
      return true;
    }
    if (RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(value)) {
      final parts = value.split('.').map(int.tryParse).toList();
      if (parts.any((part) => part == null)) {
        return false;
      }
      final a = parts[0]!;
      final b = parts[1]!;
      if (a == 10 || a == 127) {
        return true;
      }
      if (a == 192 && b == 168) {
        return true;
      }
      if (a == 172 && b >= 16 && b <= 31) {
        return true;
      }
    }
    return !value.contains('.');
  }

  List<_LaunchFact> _targetFacts() {
    final uri = _parsedTargetUri();
    if (uri == null) {
      return const [];
    }

    final path = uri.path.trim().isEmpty ? '/' : uri.path.trim();
    return [
      _LaunchFact(title: 'Хост', value: uri.host),
      _LaunchFact(title: 'Схема', value: uri.scheme.toUpperCase()),
      _LaunchFact(
        title: 'Контур',
        value: _isLocalOrPrivateHost(uri.host) ? 'Локальный' : 'Внешний',
      ),
      _LaunchFact(title: 'Стартовый путь', value: path),
    ];
  }

  List<_LaunchFact> _profileFacts(AppState state, ScanConfig config) {
    final forecast = scanConfigForecast(config);
    return [
      _LaunchFact(
        title: 'Профиль',
        value: _profileLabel(state),
      ),
      _LaunchFact(
        title: 'Обход',
        value: 'depth ${config.maxDepth} / pages ${config.maxPages}',
      ),
      _LaunchFact(
        title: 'Активные',
        value: config.active.enabled
            ? '${config.active.maxRequests} req, ${config.active.rateLimitMs} ms'
            : 'Выключены',
      ),
      _LaunchFact(
        title: 'Оценка',
        value: forecast.durationLabel,
      ),
      _LaunchFact(
        title: 'Риск',
        value: forecast.riskLabel,
      ),
    ];
  }

  List<String> _launchWarnings(ScanConfig config) {
    final warnings = <String>[
      ..._targetWarnings(),
    ];

    if (!config.verifyTls) {
      warnings.add('Проверка TLS отключена в конфиге.');
    }
    if (!config.respectRobots) {
      warnings.add('robots.txt будет проигнорирован.');
    }
    if (config.active.enabled && config.active.maxRequests >= 180) {
      warnings.add('Профиль создаст заметную активную нагрузку на цель.');
    }
    if (config.active.enabled && config.active.paths.length > 4) {
      warnings.add(
          'Активный словарь путей расширен: проверьте допустимость такого запуска.');
    }
    return warnings;
  }

  List<String> _launchChecklist(AppState state, ScanConfig config) {
    final uri = _parsedTargetUri();
    final forecast = scanConfigForecast(config);
    return [
      'Цель: ${uri == null ? 'не определена' : _normalizedTargetUrl()}',
      'Профиль: ${_profileLabel(state)}',
      'Пассивный обход: depth ${config.maxDepth}, pages ${config.maxPages}',
      config.active.enabled
          ? 'Активные проверки включены: ${config.active.maxRequests} запросов'
          : 'Активные проверки отключены',
      'Оценка времени: ${forecast.durationLabel}',
    ];
  }

  List<_AgentEvent> _collectEvents(AppState state) {
    if (!_hasActiveDraftLaunch(state)) {
      return const [];
    }

    final scanId = state.scanId.trim();
    final events = <_AgentEvent>[];

    for (final item in state.progress) {
      if (scanId.isNotEmpty && item.jobId != scanId) {
        continue;
      }

      final type = (item.type ?? '').toLowerCase();
      if (type == 'step') {
        events.add(
          _AgentEvent(
            timestamp: item.timestamp,
            title: _stepLabel(item.step ?? ''),
            detail: _detailText(item),
            status: (item.status ?? '').toLowerCase(),
          ),
        );
      } else if (type == 'scan') {
        events.add(
          _AgentEvent(
            timestamp: item.timestamp,
            title: 'Сканирование',
            detail: _scanStatusLabel((item.status ?? '').toLowerCase()),
            status: (item.status ?? '').toLowerCase(),
          ),
        );
      }
    }

    return events.length > 28 ? events.sublist(events.length - 28) : events;
  }

  bool _hasActiveDraftLaunch(AppState state) {
    final active = state.scanStatus == ScanStatus.running ||
        state.scanStatus == ScanStatus.queued;
    if (!active) {
      return false;
    }

    final draftUrl = _launchUrl().trim();
    final activeUrl = state.scanUrl.trim();
    if (draftUrl.isEmpty || activeUrl.isEmpty) {
      return false;
    }

    return draftUrl == activeUrl;
  }

  String _detailText(ProgressItem item) {
    final detail = (item.detail ?? '').trim();
    if (detail.isNotEmpty) {
      return detail;
    }
    return _eventStatusLabel((item.status ?? '').toLowerCase());
  }

  String _stepLabel(String step) {
    switch (step.trim()) {
      case 'plan':
        return 'Планирование';
      case 'passive-scan':
        return 'Пассивные проверки';
      case 'active-scan':
        return 'Активные проверки';
      case 'get_root':
        return 'Проверка доступности';
      case 'tls_info':
        return 'Проверка TLS';
      case 'crawl':
        return 'Обход страниц и форм';
      case 'check_security_headers':
        return 'Проверка заголовков';
      case 'check_common_files':
        return 'Проверка чувствительных файлов';
      case 'check_dir_listing':
        return 'Проверка листинга директорий';
      case 'active_checks':
        return 'Активные тесты';
      case 'server':
        return 'Запуск сервера';
      case 'ws':
        return 'Подключение канала событий';
      case 'prepare':
        return 'Подготовка';
      default:
        return step.isEmpty ? 'Событие' : step;
    }
  }

  String _scanStatusLabel(String status) {
    switch (status) {
      case 'queued':
        return 'В очереди';
      case 'running':
        return 'Выполняется';
      case 'completed':
        return 'Завершено';
      case 'failed':
        return 'Ошибка';
      case 'canceled':
        return 'Остановлено';
      default:
        return status.isEmpty ? 'Событие сканирования' : status;
    }
  }

  String _eventStatusLabel(String status) {
    switch (status) {
      case 'running':
        return 'В работе';
      case 'completed':
        return 'Готово';
      case 'skipped':
        return 'Пропущено';
      case 'failed':
        return 'Ошибка';
      case 'canceled':
        return 'Остановлено';
      case 'queued':
        return 'В очереди';
      case 'initialized':
        return 'Запуск';
      default:
        return status.isEmpty ? 'Событие' : status;
    }
  }

  Color _statusColor(String status, ColorScheme scheme) {
    switch (status) {
      case 'running':
        return scheme.primary;
      case 'completed':
        return Colors.green;
      case 'skipped':
        return scheme.outlineVariant;
      case 'failed':
        return scheme.error;
      case 'canceled':
        return scheme.outline;
      case 'queued':
        return scheme.secondary;
      case 'initialized':
        return scheme.primary.withValues(alpha: 0.6);
      default:
        return scheme.onSurfaceVariant;
    }
  }

  String _formatEventTime(DateTime time) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  // ignore: unused_element
  String _statusLabel(ScanStatus status) {
    switch (status) {
      case ScanStatus.completed:
        return 'Завершено';
      case ScanStatus.running:
        return 'Выполняется';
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
}

class _LaunchFact {
  const _LaunchFact({
    required this.title,
    required this.value,
  });

  final String title;
  final String value;
}
