import 'package:flutter/foundation.dart';

enum HelpGuideKind { guide, vulnerability, diagnostic }

@immutable
class HelpGuideEntry {
  const HelpGuideEntry({
    required this.id,
    required this.title,
    required this.summary,
    required this.shortSummary,
    required this.category,
    required this.tags,
    required this.kind,
    required this.sections,
    required this.resources,
    required this.relatedIds,
    required this.verifySteps,
    required this.lookFor,
    required this.commonCauses,
    this.severity,
    this.riskNote,
    this.acceptableNote,
  });

  factory HelpGuideEntry.fromJson(Map<String, dynamic> json) {
    final rawSections = json['sections'];
    final sections = rawSections is List
        ? rawSections
            .whereType<Map>()
            .map(
              (item) => HelpGuideSection.fromJson(
                item.map((key, value) => MapEntry('$key', value)),
              ),
            )
            .toList()
        : const <HelpGuideSection>[];

    return HelpGuideEntry(
      id: _stringFrom(json['id']),
      title: _stringFrom(json['title']),
      summary: _stringFrom(json['summary']),
      shortSummary: _stringFrom(json['short_summary']),
      category: _stringFrom(json['category']),
      tags: _stringListFrom(json['tags']),
      kind: helpGuideKindFromJson(_stringFrom(json['kind'])),
      sections: sections,
      resources: _resourceListFrom(json['resources']),
      relatedIds: _stringListFrom(json['related_ids']),
      verifySteps: _stringListFrom(json['verify_steps']),
      lookFor: _stringListFrom(json['look_for']),
      commonCauses: _stringListFrom(json['common_causes']),
      severity: _nullableStringFrom(json['severity']),
      riskNote: _nullableStringFrom(json['risk_note']),
      acceptableNote: _nullableStringFrom(json['acceptable_note']),
    );
  }

  final String id;
  final String title;
  final String summary;
  final String shortSummary;
  final String category;
  final List<String> tags;
  final HelpGuideKind kind;
  final List<HelpGuideSection> sections;
  final List<HelpGuideResource> resources;
  final List<String> relatedIds;
  final List<String> verifySteps;
  final List<String> lookFor;
  final List<String> commonCauses;
  final String? severity;
  final String? riskNote;
  final String? acceptableNote;

  String get listSummary => shortSummary.isEmpty ? summary : shortSummary;
}

@immutable
class HelpGuideSection {
  const HelpGuideSection({
    required this.title,
    required this.body,
    this.bullets = false,
  });

  factory HelpGuideSection.fromJson(Map<String, dynamic> json) {
    return HelpGuideSection(
      title: _stringFrom(json['title']),
      body: _stringListFrom(json['body']),
      bullets: json['bullets'] == true,
    );
  }

  final String title;
  final List<String> body;
  final bool bullets;
}

@immutable
class HelpGuideResource {
  const HelpGuideResource({
    required this.title,
    required this.url,
    required this.kind,
    required this.source,
    required this.group,
    required this.priority,
  });

  factory HelpGuideResource.fromJson(Map<String, dynamic> json) {
    return HelpGuideResource(
      title: _stringFrom(json['title']),
      url: _stringFrom(json['url']),
      kind: _stringFrom(json['kind']),
      source: _stringFrom(json['source']),
      group: _stringFrom(json['group']),
      priority: _intFrom(json['priority']),
    );
  }

  final String title;
  final String url;
  final String kind;
  final String source;
  final String group;
  final int priority;
}

HelpGuideKind helpGuideKindFromJson(String value) {
  switch (value.trim().toLowerCase()) {
    case 'guide':
      return HelpGuideKind.guide;
    case 'diagnostic':
      return HelpGuideKind.diagnostic;
    case 'vulnerability':
    default:
      return HelpGuideKind.vulnerability;
  }
}

String helpGuideKindLabel(HelpGuideKind kind) {
  switch (kind) {
    case HelpGuideKind.guide:
      return 'Гайд';
    case HelpGuideKind.vulnerability:
      return 'Находка';
    case HelpGuideKind.diagnostic:
      return 'Диагностика';
  }
}

String _stringFrom(Object? value) {
  return value == null ? '' : value.toString().trim();
}

String? _nullableStringFrom(Object? value) {
  final out = _stringFrom(value);
  return out.isEmpty ? null : out;
}

int _intFrom(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? 0;
  return 0;
}

List<String> _stringListFrom(Object? value) {
  if (value is! List) return const <String>[];
  return value
      .map((item) => item.toString().trim())
      .where((item) => item.isNotEmpty)
      .toList();
}

List<HelpGuideResource> _resourceListFrom(Object? value) {
  if (value is! List) return const <HelpGuideResource>[];
  return value
      .whereType<Map>()
      .map(
        (item) => HelpGuideResource.fromJson(
          item.map((key, val) => MapEntry('$key', val)),
        ),
      )
      .where((item) => item.title.isNotEmpty && item.url.isNotEmpty)
      .toList();
}
