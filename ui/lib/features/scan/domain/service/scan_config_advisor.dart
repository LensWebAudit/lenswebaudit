import '../entity/scan_models.dart';

class ScanConfigPreset {
  const ScanConfigPreset({
    required this.key,
    required this.label,
    required this.description,
    required this.audience,
  });

  final String key;
  final String label;
  final String description;
  final String audience;
}

class ScanConfigDiffItem {
  const ScanConfigDiffItem({
    required this.label,
    required this.currentValue,
    required this.defaultValue,
  });

  final String label;
  final String currentValue;
  final String defaultValue;
}

class ScanConfigForecast {
  const ScanConfigForecast({
    required this.estimatedDuration,
    required this.durationLabel,
    required this.loadLabel,
    required this.riskLabel,
    required this.summary,
    required this.warnings,
  });

  final Duration estimatedDuration;
  final String durationLabel;
  final String loadLabel;
  final String riskLabel;
  final String summary;
  final List<String> warnings;
}

const scanConfigPresets = <ScanConfigPreset>[
  ScanConfigPreset(
    key: 'current',
    label: 'Текущий',
    description: 'Берёт конфигурацию из настроек',
    audience: 'Ваш основной рабочий профиль',
  ),
  ScanConfigPreset(
    key: 'standard',
    label: 'Обычный сайт',
    description: 'Сбалансированный режим для внешних сайтов',
    audience: 'Публичные сайты и типовые web-приложения',
  ),
  ScanConfigPreset(
    key: 'api',
    label: 'API',
    description: 'Меньше обхода страниц, больше внимания к API-путям',
    audience: 'REST, JSON API, служебные endpoints',
  ),
  ScanConfigPreset(
    key: 'internal',
    label: 'Внутренний стенд',
    description: 'Чуть мягче проверка TLS и robots, упор на стенды',
    audience: 'Внутренние тестовые контуры и dev-среды',
  ),
  ScanConfigPreset(
    key: 'passive',
    label: 'Только пассивно',
    description: 'Без активных запросов, самый осторожный режим',
    audience: 'Первичный просмотр и осторожный аудит',
  ),
  ScanConfigPreset(
    key: 'deep',
    label: 'Активно и глубоко',
    description: 'Глубокий обход и расширенные активные лимиты',
    audience: 'Локальные стенды и полный прогон',
  ),
];

ScanConfig presetConfig(String key, {ScanConfig? current}) {
  final standard = ScanConfig.defaults();
  switch (key) {
    case 'current':
      return current ?? standard;
    case 'api':
      return standard.copyWith(
        maxDepth: 1,
        maxPages: 24,
        maxDirsToCheck: 8,
        maxFilesToCheck: 10,
        active: standard.active.copyWith(
          enabled: true,
          maxRequests: 90,
          rateLimitMs: 300,
          enableXss: false,
          paths: <String>[
            '/api',
            '/api/v1',
            '/graphql',
            '/swagger',
            '/swagger-ui/',
          ],
        ),
      );
    case 'internal':
      return standard.copyWith(
        maxDepth: 2,
        maxPages: 30,
        verifyTls: false,
        respectRobots: false,
        active: standard.active.copyWith(
          enabled: true,
          maxRequests: 100,
          rateLimitMs: 250,
          paths: <String>[
            ...standard.active.paths,
            '/actuator',
            '/debug',
          ],
        ),
      );
    case 'passive':
      return standard.copyWith(
        maxDepth: 1,
        maxPages: 20,
        active: standard.active.copyWith(enabled: false),
      );
    case 'deep':
      return standard.copyWith(
        maxDepth: 3,
        maxPages: 80,
        maxDirsToCheck: 20,
        maxFilesToCheck: 30,
        active: standard.active.copyWith(
          enabled: true,
          maxRequests: 200,
          rateLimitMs: 200,
          maxFormTests: 10,
          maxParamTests: 30,
          paths: <String>[
            ...standard.active.paths,
            '/swagger',
            '/swagger-ui/',
            '/api',
            '/api/v1',
          ],
        ),
      );
    case 'standard':
    default:
      return standard;
  }
}

List<ScanConfigDiffItem> scanConfigDiff(ScanConfig config, {ScanConfig? base}) {
  final standard = base ?? ScanConfig.defaults();
  final diffs = <ScanConfigDiffItem>[];

  void compareValue(String label, Object left, Object right) {
    if ('$left' == '$right') {
      return;
    }
    diffs.add(
      ScanConfigDiffItem(
        label: label,
        currentValue: '$left',
        defaultValue: '$right',
      ),
    );
  }

  compareValue('Глубина обхода', config.maxDepth, standard.maxDepth);
  compareValue('Лимит страниц', config.maxPages, standard.maxPages);
  compareValue('Таймаут', '${config.timeoutSec} с', '${standard.timeoutSec} с');
  compareValue(
    'Лимит ответа',
    '${config.maxResponseBytes} байт',
    '${standard.maxResponseBytes} байт',
  );
  compareValue('User-Agent', config.userAgent, standard.userAgent);
  compareValue(
    'Исключённые префиксы',
    config.excludePrefixes.join(', '),
    standard.excludePrefixes.join(', '),
  );
  compareValue(
    'robots.txt',
    config.respectRobots ? 'учитывается' : 'игнорируется',
    standard.respectRobots ? 'учитывается' : 'игнорируется',
  );
  compareValue(
    'TLS-проверка',
    config.verifyTls ? 'включена' : 'выключена',
    standard.verifyTls ? 'включена' : 'выключена',
  );
  compareValue(
    'Проверка директорий',
    config.maxDirsToCheck,
    standard.maxDirsToCheck,
  );
  compareValue(
      'Проверка файлов', config.maxFilesToCheck, standard.maxFilesToCheck);
  compareValue(
    'Активные проверки',
    config.active.enabled ? 'включены' : 'выключены',
    standard.active.enabled ? 'включены' : 'выключены',
  );
  compareValue(
    'Активные запросы',
    config.active.maxRequests,
    standard.active.maxRequests,
  );
  compareValue(
    'Пауза active',
    '${config.active.rateLimitMs} мс',
    '${standard.active.rateLimitMs} мс',
  );
  compareValue(
    'Макс. GET-форм',
    config.active.maxFormTests,
    standard.active.maxFormTests,
  );
  compareValue(
    'Макс. параметров',
    config.active.maxParamTests,
    standard.active.maxParamTests,
  );
  compareValue(
    'TRACE и OPTIONS',
    config.active.enableMethodTests ? 'включены' : 'выключены',
    standard.active.enableMethodTests ? 'включены' : 'выключены',
  );
  compareValue(
    'XSS-проверки',
    config.active.enableXss ? 'включены' : 'выключены',
    standard.active.enableXss ? 'включены' : 'выключены',
  );
  compareValue(
    'SQLi-проверки',
    config.active.enableSqli ? 'включены' : 'выключены',
    standard.active.enableSqli ? 'включены' : 'выключены',
  );
  compareValue(
    'Список путей',
    config.active.paths.join(', '),
    standard.active.paths.join(', '),
  );
  compareValue(
    'SQL-команды',
    config.active.sqlPayloads.join(' | '),
    standard.active.sqlPayloads.join(' | '),
  );

  return diffs;
}

ScanConfigForecast scanConfigForecast(ScanConfig config) {
  final crawlSeconds = config.maxPages.clamp(1, 200) * 0.22;
  final activeSeconds = config.active.enabled
      ? config.active.maxRequests.clamp(0, 250) *
          ((config.active.rateLimitMs / 1000).clamp(0.05, 5.0) * 0.35)
      : 0.0;
  final total = (4 + crawlSeconds + activeSeconds).clamp(5, 600);
  final duration = Duration(seconds: total.round());

  final warnings = <String>[];
  if (!config.verifyTls) {
    warnings.add('TLS-проверка отключена.');
  }
  if (!config.respectRobots) {
    warnings.add('robots.txt будет проигнорирован.');
  }
  if (config.active.enabled && config.active.maxRequests >= 180) {
    warnings.add('Активная нагрузка на цель будет заметной.');
  }
  if (config.active.enabled && config.active.rateLimitMs <= 150) {
    warnings.add('Пауза между active-запросами очень маленькая.');
  }
  if (config.active.sqlPayloads.length > 20) {
    warnings
        .add('Список SQL-команд длинный: SQLi-проверка займёт больше времени.');
  }
  if (config.maxPages >= 70) {
    warnings.add('Обход страниц будет длиннее обычного.');
  }

  final loadLabel = !config.active.enabled
      ? 'Низкая'
      : (config.maxPages >= 70 || config.active.maxRequests >= 180)
          ? 'Высокая'
          : 'Средняя';

  String riskLabel;
  String summary;
  if (!config.active.enabled &&
      config.maxPages <= 30 &&
      config.maxDepth <= 2 &&
      config.verifyTls) {
    riskLabel = 'Безопасно';
    summary = 'Осторожный режим без заметной активной нагрузки.';
  } else if (!config.active.enabled ||
      (config.active.maxRequests <= 140 &&
          config.active.rateLimitMs >= 200 &&
          config.maxPages <= 60)) {
    riskLabel = 'Умеренно';
    summary = 'Сбалансированная конфигурация для обычного запуска.';
  } else {
    riskLabel = 'Агрессивно';
    summary =
        'Конфигурация заметно нагружает цель и подходит не для всех контуров.';
  }

  return ScanConfigForecast(
    estimatedDuration: duration,
    durationLabel: _formatEta(duration),
    loadLabel: loadLabel,
    riskLabel: riskLabel,
    summary: summary,
    warnings: warnings,
  );
}

String? normalizedTargetHost(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final normalized = trimmed.contains('://') ? trimmed : 'https://$trimmed';
  final uri = Uri.tryParse(normalized);
  final host = uri?.host.trim().toLowerCase() ?? '';
  return host.isEmpty ? null : host;
}

String _formatEta(Duration duration) {
  final minutes = duration.inMinutes;
  final seconds = duration.inSeconds % 60;
  if (minutes <= 0) {
    return '$seconds с';
  }
  return '$minutes м $seconds с';
}
