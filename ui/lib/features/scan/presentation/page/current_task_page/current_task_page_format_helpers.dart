part of current_task_page;

extension _CurrentTaskPageFormatHelpers on _CurrentTaskPageState {
  String _stepTitle(ProgressItem item) {
    final step = item.step ?? '';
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
      case 'server':
        return 'Запуск сервера';
      case 'ws':
        return 'Канал событий';
      case 'prepare':
        return 'Подготовка';
      default:
        if (step.isEmpty) {
          final type = item.type ?? 'Событие';
          return type.toLowerCase() == 'scan' ? 'Сканирование' : type;
        }
        return step;
    }
  }

  String _eventDetail(ProgressItem item) {
    final detail = (item.detail ?? '').trim();
    final raw = item.raw.trim();
    if (detail.isNotEmpty) {
      return detail;
    }
    return raw.isEmpty ? 'Нет деталей' : raw;
  }

  String _currentStageTitle(List<ProgressItem> events) {
    for (final item in events.reversed) {
      final type = (item.type ?? '').toLowerCase().trim();
      final step = (item.step ?? '').toLowerCase().trim();
      if (type == 'snapshot' || type == 'hello' || type == 'pong') {
        continue;
      }
      if (step == 'plan') {
        continue;
      }
      return _stepTitle(item);
    }
    return 'Ожидание';
  }

  String _scanStatusLabel(ScanStatus status) {
    switch (status) {
      case ScanStatus.queued:
        return 'В очереди';
      case ScanStatus.running:
        return 'Выполняется';
      case ScanStatus.completed:
        return 'Завершено';
      case ScanStatus.failed:
      case ScanStatus.error:
        return 'Ошибка';
      case ScanStatus.canceled:
        return 'Остановлено';
      case ScanStatus.idle:
        return 'Ожидание';
    }
  }

  String _serverStateLabel(ServerStatus status) {
    if (status == ServerStatus.running) return 'Работает';
    if (status == ServerStatus.starting) return 'Запускается';
    if (status == ServerStatus.error) return 'Ошибка';
    return 'Остановлен';
  }

  String _scanProfileLabel(ScanConfig config) {
    if (!config.active.enabled) {
      return 'Пассивный';
    }
    if (config.maxPages >= 80 || config.active.maxRequests >= 160) {
      return 'Расширенный';
    }
    if (config.maxPages <= 20 && config.active.maxRequests <= 60) {
      return 'Быстрый';
    }
    return 'Стандартный';
  }

  Future<void> _confirmStop(BuildContext context, String scanId) async {
    final state = AppStateScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Остановить проверку?'),
        content: const Text(
          'Текущий локальный запуск будет прерван.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Остановить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await state.cancelScan(scanId);
    }
  }

  String _eventStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Ожидание';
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

  String _formatDuration(Duration? duration) {
    if (duration == null) {
      return '-';
    }
    final seconds = duration.inSeconds;
    if (seconds <= 0) {
      return '0 с';
    }
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;
    if (hours > 0) {
      return '${hours}ч ${minutes}м';
    }
    if (minutes > 0) {
      return '${minutes}м ${remainingSeconds}с';
    }
    return '$remainingSeconds с';
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final second = local.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }
}
