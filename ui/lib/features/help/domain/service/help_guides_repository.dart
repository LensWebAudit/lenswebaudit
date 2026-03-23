import 'dart:convert';

import 'package:flutter/services.dart';

import '../entity/help_guide_models.dart';

class HelpGuidesRepository {
  const HelpGuidesRepository();

  static const assetPath = 'assets/help/guides.json';

  Future<List<HelpGuideEntry>> loadEntries() async {
    final raw = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('Help guides payload must be an object.');
    }
    final payload = decoded.map((key, value) => MapEntry('$key', value));
    final rawEntries = payload['entries'];
    if (rawEntries is! List) {
      throw const FormatException('Help guides payload must include entries.');
    }
    return rawEntries
        .whereType<Map>()
        .map(
          (entry) => HelpGuideEntry.fromJson(
            entry.map((key, value) => MapEntry('$key', value)),
          ),
        )
        .toList();
  }
}
