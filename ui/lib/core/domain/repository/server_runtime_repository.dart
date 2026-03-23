import '../entity/runtime_models.dart';

abstract class ServerRuntimeRepository {
  Stream<RuntimeEvent> get events;

  bool get isSocketConnected;

  Future<void> start(ServerProcessConfig config);

  Future<void> stop();

  Future<void> connect(Uri uri);

  Future<void> disconnect();

  void dispose();
}
