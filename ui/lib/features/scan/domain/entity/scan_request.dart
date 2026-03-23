import '../../../../core/domain/entity/ai_models.dart';
import 'scan_models.dart';

class ScanRequest {
  const ScanRequest({
    required this.url,
    required this.includeAi,
    required this.aiConfig,
    required this.config,
  });

  final String url;
  final bool includeAi;
  final AiConfig aiConfig;
  final ScanConfig config;

  Map<String, dynamic> toJson() {
    return {
      'url': url,
      'include_ai': includeAi,
      'ai_config': aiConfig.toJson(),
      'config': config.toJson(),
    };
  }
}
