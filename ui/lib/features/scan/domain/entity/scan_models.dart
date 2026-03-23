import 'package:flutter/foundation.dart';

enum ScanStatus { idle, queued, running, completed, failed, error, canceled }

@immutable
class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.url,
    required this.startedAt,
    required this.status,
    required this.job,
  });

  final String id;
  final String url;
  final DateTime startedAt;
  final ScanStatus status;
  final Map<String, dynamic> job;
}

@immutable
class ActiveConfig {
  const ActiveConfig({
    required this.enabled,
    required this.maxRequests,
    required this.rateLimitMs,
    required this.maxFormTests,
    required this.maxParamTests,
    required this.enableMethodTests,
    required this.enableXss,
    required this.enableSqli,
    required this.paths,
    required this.sqlPayloads,
  });

  final bool enabled;
  final int maxRequests;
  final int rateLimitMs;
  final int maxFormTests;
  final int maxParamTests;
  final bool enableMethodTests;
  final bool enableXss;
  final bool enableSqli;
  final List<String> paths;
  final List<String> sqlPayloads;

  static ActiveConfig defaults() {
    return const ActiveConfig(
      enabled: true,
      maxRequests: 120,
      rateLimitMs: 250,
      maxFormTests: 6,
      maxParamTests: 20,
      enableMethodTests: true,
      enableXss: true,
      enableSqli: true,
      paths: <String>['/admin', '/login', '/backup', '/uploads'],
      sqlPayloads: <String>[
        "'",
        "1' OR '1'='1",
        "1' OR SLEEP({{delay}})-- ",
        "1';SELECT pg_sleep({{delay}})--",
        "1';WAITFOR DELAY '0:0:{{delay}}'--",
      ],
    );
  }

  static ActiveConfig fromJson(Map<String, dynamic> json) {
    int asInt(String key, int fallback) {
      final v = json[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    bool asBool(String key, bool fallback) {
      final v = json[key];
      if (v is bool) return v;
      if (v is String) return v.toLowerCase() == 'true';
      return fallback;
    }

    List<String> asList(String key, List<String> fallback) {
      final v = json[key];
      if (v is List) {
        return v.map((e) => '$e').where((e) => e.isNotEmpty).toList();
      }
      return fallback;
    }

    final def = ActiveConfig.defaults();
    return ActiveConfig(
      enabled: asBool('enabled', def.enabled),
      maxRequests: asInt('max_requests', def.maxRequests),
      rateLimitMs: asInt('rate_limit_ms', def.rateLimitMs),
      maxFormTests: asInt('max_form_tests', def.maxFormTests),
      maxParamTests: asInt('max_param_tests', def.maxParamTests),
      enableMethodTests: asBool('enable_method_tests', def.enableMethodTests),
      enableXss: asBool('enable_xss', def.enableXss),
      enableSqli: asBool('enable_sqli', def.enableSqli),
      paths: asList('paths', def.paths),
      sqlPayloads: asList('sql_payloads', def.sqlPayloads),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'enabled': enabled,
      'max_requests': maxRequests,
      'rate_limit_ms': rateLimitMs,
      'max_form_tests': maxFormTests,
      'max_param_tests': maxParamTests,
      'enable_method_tests': enableMethodTests,
      'enable_xss': enableXss,
      'enable_sqli': enableSqli,
      'paths': paths,
      'sql_payloads': sqlPayloads,
    };
  }

  ActiveConfig copyWith({
    bool? enabled,
    int? maxRequests,
    int? rateLimitMs,
    int? maxFormTests,
    int? maxParamTests,
    bool? enableMethodTests,
    bool? enableXss,
    bool? enableSqli,
    List<String>? paths,
    List<String>? sqlPayloads,
  }) {
    return ActiveConfig(
      enabled: enabled ?? this.enabled,
      maxRequests: maxRequests ?? this.maxRequests,
      rateLimitMs: rateLimitMs ?? this.rateLimitMs,
      maxFormTests: maxFormTests ?? this.maxFormTests,
      maxParamTests: maxParamTests ?? this.maxParamTests,
      enableMethodTests: enableMethodTests ?? this.enableMethodTests,
      enableXss: enableXss ?? this.enableXss,
      enableSqli: enableSqli ?? this.enableSqli,
      paths: paths ?? this.paths,
      sqlPayloads: sqlPayloads ?? this.sqlPayloads,
    );
  }
}

@immutable
class ScanConfig {
  const ScanConfig({
    required this.maxDepth,
    required this.maxPages,
    required this.timeoutSec,
    required this.maxResponseBytes,
    required this.userAgent,
    required this.excludePrefixes,
    required this.respectRobots,
    required this.verifyTls,
    required this.maxDirsToCheck,
    required this.maxFilesToCheck,
    required this.active,
  });

  final int maxDepth;
  final int maxPages;
  final int timeoutSec;
  final int maxResponseBytes;
  final String userAgent;
  final List<String> excludePrefixes;
  final bool respectRobots;
  final bool verifyTls;
  final int maxDirsToCheck;
  final int maxFilesToCheck;
  final ActiveConfig active;

  static ScanConfig defaults() {
    return ScanConfig(
      maxDepth: 2,
      maxPages: 40,
      timeoutSec: 10,
      maxResponseBytes: 1000000,
      userAgent: 'LensWebAudit/0.1 (ui)',
      excludePrefixes: const <String>[],
      respectRobots: true,
      verifyTls: true,
      maxDirsToCheck: 12,
      maxFilesToCheck: 18,
      active: ActiveConfig.defaults(),
    );
  }

  static ScanConfig fromJson(Map<String, dynamic> json) {
    int asInt(String key, int fallback) {
      final v = json[key];
      if (v is int) return v;
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    bool asBool(String key, bool fallback) {
      final v = json[key];
      if (v is bool) return v;
      if (v is String) return v.toLowerCase() == 'true';
      return fallback;
    }

    List<String> asList(String key, List<String> fallback) {
      final v = json[key];
      if (v is List) {
        return v.map((e) => '$e').where((e) => e.isNotEmpty).toList();
      }
      return fallback;
    }

    final def = ScanConfig.defaults();
    return ScanConfig(
      maxDepth: asInt('max_depth', def.maxDepth),
      maxPages: asInt('max_pages', def.maxPages),
      timeoutSec: asInt('timeout_sec', def.timeoutSec),
      maxResponseBytes: asInt('max_response_bytes', def.maxResponseBytes),
      userAgent: (json['user_agent'] as String?) ?? def.userAgent,
      excludePrefixes: asList('exclude_prefixes', def.excludePrefixes),
      respectRobots: asBool('respect_robots', def.respectRobots),
      verifyTls: asBool('verify_tls', def.verifyTls),
      maxDirsToCheck: asInt('max_dirs_to_check', def.maxDirsToCheck),
      maxFilesToCheck: asInt('max_files_to_check', def.maxFilesToCheck),
      active: ActiveConfig.fromJson(
        (json['active'] as Map?)?.map((k, v) => MapEntry('$k', v)) ??
            <String, dynamic>{},
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'max_depth': maxDepth,
      'max_pages': maxPages,
      'timeout_sec': timeoutSec,
      'max_response_bytes': maxResponseBytes,
      'user_agent': userAgent,
      'exclude_prefixes': excludePrefixes,
      'respect_robots': respectRobots,
      'verify_tls': verifyTls,
      'max_dirs_to_check': maxDirsToCheck,
      'max_files_to_check': maxFilesToCheck,
      'active': active.toJson(),
    };
  }

  ScanConfig copyWith({
    int? maxDepth,
    int? maxPages,
    int? timeoutSec,
    int? maxResponseBytes,
    String? userAgent,
    List<String>? excludePrefixes,
    bool? respectRobots,
    bool? verifyTls,
    int? maxDirsToCheck,
    int? maxFilesToCheck,
    ActiveConfig? active,
  }) {
    return ScanConfig(
      maxDepth: maxDepth ?? this.maxDepth,
      maxPages: maxPages ?? this.maxPages,
      timeoutSec: timeoutSec ?? this.timeoutSec,
      maxResponseBytes: maxResponseBytes ?? this.maxResponseBytes,
      userAgent: userAgent ?? this.userAgent,
      excludePrefixes: excludePrefixes ?? this.excludePrefixes,
      respectRobots: respectRobots ?? this.respectRobots,
      verifyTls: verifyTls ?? this.verifyTls,
      maxDirsToCheck: maxDirsToCheck ?? this.maxDirsToCheck,
      maxFilesToCheck: maxFilesToCheck ?? this.maxFilesToCheck,
      active: active ?? this.active,
    );
  }
}
