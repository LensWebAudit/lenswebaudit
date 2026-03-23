abstract class ScanRepository {
  Future<bool> checkHealth({required String host, required int port});

  Future<List<Map<String, dynamic>>> fetchScans({
    required String host,
    required int port,
    int limit = 50,
  });

  Future<Map<String, dynamic>?> fetchDefaultConfig({
    required String host,
    required int port,
  });

  Future<Map<String, dynamic>?> fetchScan({
    required String host,
    required int port,
    required String id,
  });

  Future<Map<String, dynamic>?> startScan({
    required String host,
    required int port,
    required Map<String, dynamic> payload,
  });

  Future<bool> cancelScan({
    required String host,
    required int port,
    required String id,
  });

  Future<String?> fetchReport({
    required String host,
    required int port,
    required String id,
    required String format,
  });
}
