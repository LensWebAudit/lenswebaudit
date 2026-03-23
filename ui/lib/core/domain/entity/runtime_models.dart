enum RuntimeEventKind {
  processStarted,
  processExited,
  processOutput,
  socketConnected,
  socketDisconnected,
  socketMessage,
  socketError,
}

class ServerProcessConfig {
  const ServerProcessConfig({
    required this.executablePath,
    required this.arguments,
  });

  final String executablePath;
  final List<String> arguments;
}

class RuntimeEvent {
  const RuntimeEvent({
    required this.kind,
    this.message,
    this.isError = false,
    this.exitCode,
    this.error,
  });

  final RuntimeEventKind kind;
  final String? message;
  final bool isError;
  final int? exitCode;
  final Object? error;
}
