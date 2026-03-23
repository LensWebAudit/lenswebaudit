import '../../data/storage/log_store.dart';
import '../../../features/settings/data/storage/scan_profile_store.dart';
import '../../data/service/server_runtime_service.dart';
import '../repository/server_runtime_repository.dart';
import '../../../features/scan/data/repository/scan_repository_impl.dart';
import '../../../features/scan/domain/repository/scan_repository.dart';
import '../../../features/scan/domain/use_case/scan_use_cases.dart';

class AppDi {
  AppDi._();

  static final LogStore logStore = LogStore();
  static final ScanProfileStore scanProfileStore = ScanProfileStore();
  static final ScanRepository scanRepository = ScanRepositoryImpl();
  static final ServerRuntimeRepository serverRuntimeRepository =
      ServerRuntimeService();

  static final CheckServerHealthUseCase checkServerHealthUseCase =
      CheckServerHealthUseCase(scanRepository);
  static final LoadScanHistoryUseCase loadScanHistoryUseCase =
      LoadScanHistoryUseCase(scanRepository);
  static final LoadDefaultScanConfigUseCase loadDefaultScanConfigUseCase =
      LoadDefaultScanConfigUseCase(scanRepository);
  static final FetchScanUseCase fetchScanUseCase =
      FetchScanUseCase(scanRepository);
  static final StartScanUseCase startScanUseCase =
      StartScanUseCase(scanRepository);
  static final CancelScanUseCase cancelScanUseCase =
      CancelScanUseCase(scanRepository);
  static final FetchReportUseCase fetchReportUseCase =
      FetchReportUseCase(scanRepository);
}
