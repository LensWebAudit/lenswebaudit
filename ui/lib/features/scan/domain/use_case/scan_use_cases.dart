import '../../../../core/domain/entity/app_connection.dart';
import '../entity/scan_request.dart';
import '../repository/scan_repository.dart';

class CheckServerHealthUseCase {
  const CheckServerHealthUseCase(this._repository);

  final ScanRepository _repository;

  Future<bool> execute(AppConnection connection) {
    return _repository.checkHealth(
      host: connection.host,
      port: connection.port,
    );
  }
}

class LoadScanHistoryUseCase {
  const LoadScanHistoryUseCase(this._repository);

  final ScanRepository _repository;

  Future<List<Map<String, dynamic>>> execute(
    AppConnection connection, {
    int limit = 50,
  }) {
    return _repository.fetchScans(
      host: connection.host,
      port: connection.port,
      limit: limit,
    );
  }
}

class LoadDefaultScanConfigUseCase {
  const LoadDefaultScanConfigUseCase(this._repository);

  final ScanRepository _repository;

  Future<Map<String, dynamic>?> execute(AppConnection connection) {
    return _repository.fetchDefaultConfig(
      host: connection.host,
      port: connection.port,
    );
  }
}

class FetchScanUseCase {
  const FetchScanUseCase(this._repository);

  final ScanRepository _repository;

  Future<Map<String, dynamic>?> execute(
    AppConnection connection,
    String id,
  ) {
    return _repository.fetchScan(
      host: connection.host,
      port: connection.port,
      id: id,
    );
  }
}

class StartScanUseCase {
  const StartScanUseCase(this._repository);

  final ScanRepository _repository;

  Future<Map<String, dynamic>?> execute(
    AppConnection connection,
    ScanRequest request,
  ) {
    return _repository.startScan(
      host: connection.host,
      port: connection.port,
      payload: request.toJson(),
    );
  }
}

class CancelScanUseCase {
  const CancelScanUseCase(this._repository);

  final ScanRepository _repository;

  Future<bool> execute(AppConnection connection, String id) {
    return _repository.cancelScan(
      host: connection.host,
      port: connection.port,
      id: id,
    );
  }
}

class FetchReportUseCase {
  const FetchReportUseCase(this._repository);

  final ScanRepository _repository;

  Future<String?> execute(
    AppConnection connection,
    String id, {
    required String format,
  }) {
    return _repository.fetchReport(
      host: connection.host,
      port: connection.port,
      id: id,
      format: format,
    );
  }
}
