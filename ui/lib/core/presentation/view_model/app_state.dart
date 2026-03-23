library app_state;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../data/storage/log_store.dart';
import '../../../features/settings/data/storage/scan_profile_store.dart';
import '../../../features/settings/domain/entity/settings_profile_models.dart';
import '../../data/translation/scan_labels.dart';
import '../../domain/di/app_di.dart';
import '../../domain/entity/ai_models.dart';
import '../../domain/entity/app_connection.dart';
import '../../domain/entity/runtime_models.dart';
import '../../domain/entity/system_models.dart';
import '../../domain/repository/server_runtime_repository.dart';
import '../../domain/validation/url_validator.dart';
import '../../../features/logs/domain/entity/log_models.dart';
import '../../../features/scan/domain/entity/scan_models.dart';
import '../../../features/scan/domain/entity/scan_request.dart';
import '../../../features/scan/domain/service/scan_config_advisor.dart';
import '../../../features/scan/domain/use_case/scan_use_cases.dart';

part 'app_state/app_state_history.dart';
part 'app_state/app_state_logging.dart';
part 'app_state/app_state_paths.dart';
part 'app_state/app_state_profiles.dart';
part 'app_state/app_state_runtime.dart';
part 'app_state/app_state_scan.dart';
part 'app_state/app_state_scope.dart';

class AppState extends ChangeNotifier {
  AppState({
    LogStore? logStore,
    ScanProfileStore? scanProfileStore,
    ServerRuntimeRepository? serverRuntimeRepository,
    CheckServerHealthUseCase? checkServerHealthUseCase,
    LoadScanHistoryUseCase? loadScanHistoryUseCase,
    LoadDefaultScanConfigUseCase? loadDefaultScanConfigUseCase,
    FetchScanUseCase? fetchScanUseCase,
    StartScanUseCase? startScanUseCase,
    CancelScanUseCase? cancelScanUseCase,
    FetchReportUseCase? fetchReportUseCase,
  })  : _logStore = logStore ?? AppDi.logStore,
        _scanProfileStore = scanProfileStore ?? AppDi.scanProfileStore,
        _serverRuntime =
            serverRuntimeRepository ?? AppDi.serverRuntimeRepository,
        _checkServerHealthUseCase =
            checkServerHealthUseCase ?? AppDi.checkServerHealthUseCase,
        _loadScanHistoryUseCase =
            loadScanHistoryUseCase ?? AppDi.loadScanHistoryUseCase,
        _loadDefaultScanConfigUseCase =
            loadDefaultScanConfigUseCase ?? AppDi.loadDefaultScanConfigUseCase,
        _fetchScanUseCase = fetchScanUseCase ?? AppDi.fetchScanUseCase,
        _startScanUseCase = startScanUseCase ?? AppDi.startScanUseCase,
        _cancelScanUseCase = cancelScanUseCase ?? AppDi.cancelScanUseCase,
        _fetchReportUseCase = fetchReportUseCase ?? AppDi.fetchReportUseCase {
    _runtimeSubscription = _serverRuntime.events.listen(_handleRuntimeEvent);
  }

  final LogStore _logStore;
  final ScanProfileStore _scanProfileStore;
  final ServerRuntimeRepository _serverRuntime;
  final CheckServerHealthUseCase _checkServerHealthUseCase;
  final LoadScanHistoryUseCase _loadScanHistoryUseCase;
  final LoadDefaultScanConfigUseCase _loadDefaultScanConfigUseCase;
  final FetchScanUseCase _fetchScanUseCase;
  final StartScanUseCase _startScanUseCase;
  final CancelScanUseCase _cancelScanUseCase;
  final FetchReportUseCase _fetchReportUseCase;
  late final StreamSubscription<RuntimeEvent> _runtimeSubscription;

  String host = '127.0.0.1';
  int port = 7071;
  String serverExePath = _defaultServerExePath();

  ServerStatus serverStatus = ServerStatus.stopped;
  String serverStatusText = 'Остановлен';

  bool includeAi = false;
  AiConfig aiConfig = AiConfig.defaults();
  ScanConfig scanConfig = ScanConfig.defaults();

  ScanStatus scanStatus = ScanStatus.idle;
  String scanId = '';
  String scanUrl = '';
  String draftUrl = '';
  Map<String, dynamic>? currentJob;
  String? faqFocusId;

  final List<ProgressItem> progress = <ProgressItem>[];
  final List<ScanRecord> history = <ScanRecord>[];
  final List<LogEntry> logs = <LogEntry>[];
  final List<SavedScanProfile> scanProfiles = <SavedScanProfile>[];
  final List<TargetProfileBinding> targetProfileBindings =
      <TargetProfileBinding>[];

  bool scanProfilesLoaded = false;

  Timer? _poller;

  String? get logFilePath => _logStore.currentPath;
  bool get wsConnected => _serverRuntime.isSocketConnected;
  Uri _wsUri() => Uri.parse('ws://$host:$port/ws');
  AppConnection get _connection => AppConnection(host: host, port: port);

  void setConnection({required String host, required int port}) {
    this.host = host.trim().isEmpty ? this.host : host.trim();
    this.port = port;
    _notifyState();
  }

  void setServerExePath(String path) {
    serverExePath = path.trim();
    _notifyState();
  }

  void setIncludeAi(bool value) {
    includeAi = value;
    _notifyState();
  }

  void setScanConfig(ScanConfig config) {
    scanConfig = config;
    _notifyState();
  }

  void setAiConfig(AiConfig config) {
    aiConfig = config;
    _notifyState();
  }

  void setDraftUrl(String url) {
    draftUrl = url.trim();
    _notifyState();
  }

  void setFaqFocus(String? id) {
    faqFocusId = id?.trim();
    _notifyState();
  }

  void _notifyState() {
    _normalizeHistory();
    notifyListeners();
  }

  void _normalizeHistory() {
    if (history.isEmpty) {
      return;
    }

    final deduped = <String, ScanRecord>{};
    for (final record in history) {
      final current = deduped[record.id];
      if (current == null || _preferHistoryRecord(record, current)) {
        deduped[record.id] = record;
      }
    }

    final normalized = deduped.values.toList()
      ..sort((left, right) => right.startedAt.compareTo(left.startedAt));
    final terminalUrls = normalized
        .where((record) => _isTerminalHistoryStatus(record.status))
        .map((record) => record.url.trim())
        .where((url) => url.isNotEmpty)
        .toSet();

    if (terminalUrls.isNotEmpty) {
      normalized.removeWhere((record) {
        final url = record.url.trim();
        if (url.isEmpty || !_isEphemeralActiveHistoryRecord(record)) {
          return false;
        }
        if (!terminalUrls.contains(url)) {
          return false;
        }
        if (record.id == scanId && _isActiveHistoryStatus(scanStatus)) {
          return false;
        }
        return true;
      });
    }

    if (_sameHistoryRecords(normalized)) {
      return;
    }

    history
      ..clear()
      ..addAll(normalized);
  }

  bool _preferHistoryRecord(ScanRecord next, ScanRecord current) {
    final statusDiff =
        _historyStatusScore(next.status) - _historyStatusScore(current.status);
    if (statusDiff != 0) {
      return statusDiff > 0;
    }

    final richnessDiff =
        _historyRecordRichness(next) - _historyRecordRichness(current);
    if (richnessDiff != 0) {
      return richnessDiff > 0;
    }

    return next.startedAt.isAfter(current.startedAt);
  }

  int _historyStatusScore(ScanStatus status) {
    if (_isTerminalHistoryStatus(status)) {
      return 3;
    }
    if (status == ScanStatus.running) {
      return 2;
    }
    if (status == ScanStatus.queued) {
      return 1;
    }
    return 0;
  }

  int _historyRecordRichness(ScanRecord record) {
    final job = record.job;
    var score = 0;

    if (record.url.trim().isNotEmpty) {
      score += 1;
    }
    if ((job['url'] ?? '').toString().trim().isNotEmpty) {
      score += 1;
    }
    if ((job['input_url'] ?? '').toString().trim().isNotEmpty) {
      score += 1;
    }
    if ((job['started_utc'] ?? '').toString().trim().isNotEmpty) {
      score += 1;
    }
    if ((job['ended_utc'] ?? '').toString().trim().isNotEmpty) {
      score += 1;
    }
    if (job['result'] != null) {
      score += 2;
    }
    if (job['ai'] != null) {
      score += 1;
    }

    return score;
  }

  bool _isEphemeralActiveHistoryRecord(ScanRecord record) {
    if (!_isActiveHistoryStatus(record.status)) {
      return false;
    }

    final job = record.job;
    final hasJobUrl = ((job['url'] ?? job['input_url'] ?? '') as Object?)
            ?.toString()
            .trim()
            .isNotEmpty ??
        false;
    final hasStarted = (job['started_utc'] ?? '').toString().trim().isNotEmpty;
    final hasEnded = (job['ended_utc'] ?? '').toString().trim().isNotEmpty;
    final hasResult = job['result'] != null;

    return !hasJobUrl && !hasStarted && !hasEnded && !hasResult;
  }

  bool _isActiveHistoryStatus(ScanStatus status) {
    return status == ScanStatus.running || status == ScanStatus.queued;
  }

  bool _isTerminalHistoryStatus(ScanStatus status) {
    return status == ScanStatus.completed ||
        status == ScanStatus.failed ||
        status == ScanStatus.error ||
        status == ScanStatus.canceled;
  }

  bool _sameHistoryRecords(List<ScanRecord> next) {
    if (next.length != history.length) {
      return false;
    }

    for (var i = 0; i < next.length; i++) {
      final left = next[i];
      final right = history[i];
      if (left.id != right.id ||
          left.url != right.url ||
          left.status != right.status ||
          left.startedAt != right.startedAt) {
        return false;
      }
    }

    return true;
  }

  @override
  void dispose() {
    _poller?.cancel();
    unawaited(_serverRuntime.disconnect());
    unawaited(_runtimeSubscription.cancel());
    _serverRuntime.dispose();
    super.dispose();
  }
}
