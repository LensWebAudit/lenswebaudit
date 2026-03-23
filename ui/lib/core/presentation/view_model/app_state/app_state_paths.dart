part of app_state;

extension _AppStatePaths on AppState {
  List<String> _buildServerArgs() {
    return <String>[
      '--addr',
      host,
      '--port',
      '$port',
      if (pid > 0) ...<String>['--parent-pid', '$pid'],
    ];
  }
}

String _defaultServerExePath() {
  final candidates =
      kReleaseMode ? _releaseServerCandidates() : _debugServerCandidates();
  return _resolveFirstExisting(candidates, _serverBinaryName());
}

String _resolveFirstExisting(List<String> candidates, String fallback) {
  for (final candidate in candidates) {
    final resolved = _existingPath(candidate);
    if (resolved.isNotEmpty) {
      return resolved;
    }
  }
  return fallback;
}

String _existingPath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  try {
    final file = File(trimmed);
    if (file.existsSync()) {
      return file.absolute.path;
    }
  } catch (_) {
    return '';
  }
  return '';
}

List<String> _debugServerCandidates() {
  final binary = _serverBinaryName();
  return <String>[
    ..._ancestorCandidates('build/server/$binary'),
    '../build/server/$binary',
    'build/server/$binary',
    '../server/$binary',
    'server/$binary',
    binary,
  ];
}

List<String> _releaseServerCandidates() {
  final binary = _serverBinaryName();
  final executableDir = _executableDirPath();
  return <String>[
    if (executableDir.isNotEmpty)
      _joinPath([executableDir, 'data', 'server', binary]),
    'data/server/$binary',
    binary,
  ];
}

List<String> _ancestorCandidates(String relativePath) {
  final results = <String>[];
  final seen = <String>{};
  final roots = <String>[_executableDirPath(), Directory.current.path];

  for (final root in roots) {
    if (root.trim().isEmpty) {
      continue;
    }
    var directory = Directory(root).absolute;
    for (var depth = 0; depth < 8; depth++) {
      final candidate = _joinPath([directory.path, relativePath]);
      if (seen.add(candidate)) {
        results.add(candidate);
      }
      final parent = directory.parent;
      if (parent.path == directory.path) {
        break;
      }
      directory = parent;
    }
  }

  return results;
}

String _executableDirPath() {
  try {
    return File(Platform.resolvedExecutable).parent.path;
  } catch (_) {
    return '';
  }
}

String _joinPath(List<String> parts) {
  final nonEmpty = parts.where((part) => part.trim().isNotEmpty).toList();
  if (nonEmpty.isEmpty) {
    return '';
  }
  return nonEmpty.join(Platform.pathSeparator);
}

String _serverBinaryName() {
  return Platform.isWindows ? 'lenswebaudit_server.exe' : 'lenswebaudit-server';
}
