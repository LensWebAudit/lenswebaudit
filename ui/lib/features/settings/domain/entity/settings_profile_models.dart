import 'package:flutter/foundation.dart';

import '../../../scan/domain/entity/scan_models.dart';

@immutable
class SavedScanProfile {
  const SavedScanProfile({
    required this.id,
    required this.name,
    required this.note,
    required this.config,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String note;
  final ScanConfig config;
  final DateTime createdAt;
  final DateTime updatedAt;

  SavedScanProfile copyWith({
    String? id,
    String? name,
    String? note,
    ScanConfig? config,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SavedScanProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      note: note ?? this.note,
      config: config ?? this.config,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'note': note,
      'config': config.toJson(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  static SavedScanProfile fromJson(Map<String, dynamic> json) {
    DateTime asDate(String key) {
      final value = (json[key] as String?)?.trim() ?? '';
      return DateTime.tryParse(value)?.toUtc() ?? DateTime.now().toUtc();
    }

    return SavedScanProfile(
      id: (json['id'] as String?)?.trim() ?? '',
      name: (json['name'] as String?)?.trim() ?? 'Профиль',
      note: (json['note'] as String?)?.trim() ?? '',
      config: ScanConfig.fromJson(
        (json['config'] as Map?)
                ?.map((key, value) => MapEntry('$key', value)) ??
            <String, dynamic>{},
      ),
      createdAt: asDate('created_at'),
      updatedAt: asDate('updated_at'),
    );
  }
}

@immutable
class TargetProfileBinding {
  const TargetProfileBinding({
    required this.host,
    required this.profileId,
    required this.updatedAt,
  });

  final String host;
  final String profileId;
  final DateTime updatedAt;

  TargetProfileBinding copyWith({
    String? host,
    String? profileId,
    DateTime? updatedAt,
  }) {
    return TargetProfileBinding(
      host: host ?? this.host,
      profileId: profileId ?? this.profileId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'host': host,
      'profile_id': profileId,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  static TargetProfileBinding fromJson(Map<String, dynamic> json) {
    final value = (json['updated_at'] as String?)?.trim() ?? '';
    return TargetProfileBinding(
      host: (json['host'] as String?)?.trim().toLowerCase() ?? '',
      profileId: (json['profile_id'] as String?)?.trim() ?? '',
      updatedAt: DateTime.tryParse(value)?.toUtc() ?? DateTime.now().toUtc(),
    );
  }
}

@immutable
class StoredScanProfiles {
  const StoredScanProfiles({
    required this.profiles,
    required this.bindings,
  });

  final List<SavedScanProfile> profiles;
  final List<TargetProfileBinding> bindings;

  StoredScanProfiles copyWith({
    List<SavedScanProfile>? profiles,
    List<TargetProfileBinding>? bindings,
  }) {
    return StoredScanProfiles(
      profiles: profiles ?? this.profiles,
      bindings: bindings ?? this.bindings,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'profiles': profiles.map((profile) => profile.toJson()).toList(),
      'bindings': bindings.map((binding) => binding.toJson()).toList(),
    };
  }

  static StoredScanProfiles fromJson(Map<String, dynamic> json) {
    List<T> asList<T>(
      String key,
      T Function(Map<String, dynamic> value) mapper,
    ) {
      final raw = json[key];
      if (raw is! List) {
        return <T>[];
      }
      return raw
          .whereType<Map>()
          .map((item) =>
              mapper(item.map((key, value) => MapEntry('$key', value))))
          .toList();
    }

    return StoredScanProfiles(
      profiles: asList('profiles', SavedScanProfile.fromJson),
      bindings: asList('bindings', TargetProfileBinding.fromJson),
    );
  }
}
