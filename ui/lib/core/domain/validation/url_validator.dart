class UrlValidator {
  const UrlValidator._();

  static bool isLikelyUrl(String value) {
    final raw = value.trim();
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null) return false;
    if (uri.hasScheme && uri.host.isNotEmpty) return true;
    if (!uri.hasScheme && raw.contains('.')) return true;
    return false;
  }
}
