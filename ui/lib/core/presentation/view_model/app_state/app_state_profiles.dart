part of app_state;

extension AppStateProfiles on AppState {
  Future<void> loadScanProfiles() async {
    try {
      final stored = await _scanProfileStore.load();
      scanProfiles
        ..clear()
        ..addAll(
            stored.profiles.where((profile) => profile.id.trim().isNotEmpty));
      targetProfileBindings
        ..clear()
        ..addAll(
          stored.bindings.where(
            (binding) =>
                binding.host.trim().isNotEmpty &&
                binding.profileId.trim().isNotEmpty,
          ),
        );
      _cleanupProfileBindings();
      scanProfilesLoaded = true;
      _notifyState();
    } catch (error) {
      addLog(
        'Ошибка загрузки локальных профилей: $error',
        level: LogLevel.error,
        source: LogSource.ui,
      );
    }
  }

  SavedScanProfile? scanProfileById(String id) {
    final target = id.trim();
    if (target.isEmpty) {
      return null;
    }
    for (final profile in scanProfiles) {
      if (profile.id == target) {
        return profile;
      }
    }
    return null;
  }

  SavedScanProfile? scanProfileForTarget(String rawUrl) {
    final host = normalizedTargetHost(rawUrl);
    if (host == null || host.isEmpty) {
      return null;
    }
    for (final binding in targetProfileBindings) {
      if (binding.host == host) {
        return scanProfileById(binding.profileId);
      }
    }
    return null;
  }

  Future<bool> saveScanProfile(SavedScanProfile profile) async {
    final trimmedId = profile.id.trim();
    final trimmedName = profile.name.trim();
    if (trimmedId.isEmpty || trimmedName.isEmpty) {
      return false;
    }

    final index = scanProfiles.indexWhere((item) => item.id == trimmedId);
    final next = profile.copyWith(
      name: trimmedName,
      updatedAt: DateTime.now().toUtc(),
    );

    if (index >= 0) {
      scanProfiles[index] = next.copyWith(
        createdAt: scanProfiles[index].createdAt,
      );
    } else {
      scanProfiles.add(next);
    }

    scanProfiles.sort((left, right) => left.name.compareTo(right.name));
    await _persistScanProfiles();
    _notifyState();
    return true;
  }

  Future<void> deleteScanProfile(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) {
      return;
    }

    scanProfiles.removeWhere((profile) => profile.id == trimmed);
    targetProfileBindings
        .removeWhere((binding) => binding.profileId == trimmed);
    await _persistScanProfiles();
    _notifyState();
  }

  Future<bool> bindProfileToTarget({
    required String rawTarget,
    required String profileId,
  }) async {
    final host = normalizedTargetHost(rawTarget);
    final trimmedProfileId = profileId.trim();
    if (host == null || host.isEmpty || trimmedProfileId.isEmpty) {
      return false;
    }
    if (scanProfileById(trimmedProfileId) == null) {
      return false;
    }

    final next = TargetProfileBinding(
      host: host,
      profileId: trimmedProfileId,
      updatedAt: DateTime.now().toUtc(),
    );
    final index = targetProfileBindings.indexWhere((item) => item.host == host);
    if (index >= 0) {
      targetProfileBindings[index] = next;
    } else {
      targetProfileBindings.add(next);
    }
    targetProfileBindings
        .sort((left, right) => left.host.compareTo(right.host));
    await _persistScanProfiles();
    _notifyState();
    return true;
  }

  Future<void> unbindProfileTarget(String host) async {
    final normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) {
      return;
    }
    targetProfileBindings.removeWhere((binding) => binding.host == normalized);
    await _persistScanProfiles();
    _notifyState();
  }

  void _cleanupProfileBindings() {
    final existingIds = scanProfiles.map((profile) => profile.id).toSet();
    targetProfileBindings.removeWhere(
      (binding) => !existingIds.contains(binding.profileId),
    );
  }

  Future<void> _persistScanProfiles() async {
    _cleanupProfileBindings();
    await _scanProfileStore.save(
      StoredScanProfiles(
        profiles: List<SavedScanProfile>.from(scanProfiles),
        bindings: List<TargetProfileBinding>.from(targetProfileBindings),
      ),
    );
  }
}
