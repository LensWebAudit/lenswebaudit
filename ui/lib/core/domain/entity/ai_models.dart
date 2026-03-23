import 'package:flutter/foundation.dart';

@immutable
class AiConfig {
  const AiConfig({
    required this.context,
    required this.maxTopItems,
  });

  final String context;
  final int maxTopItems;

  static AiConfig defaults() {
    return const AiConfig(
      context: '',
      maxTopItems: 3,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'context': context,
      'max_top_items': maxTopItems,
    };
  }

  AiConfig copyWith({
    String? context,
    int? maxTopItems,
  }) {
    return AiConfig(
      context: context ?? this.context,
      maxTopItems: maxTopItems ?? this.maxTopItems,
    );
  }
}
