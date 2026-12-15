import '../../core/utils/url_validator.dart';

/// Detects supported media links from clipboard and deduplicates dismissed links.
class ClipboardWatcherService {
  final Set<String> _dismissedLinks = {};

  String? detectNewLink(String? rawClipboardText) {
    if (rawClipboardText == null) return null;
    final trimmed = rawClipboardText.trim();
    if (trimmed.isEmpty) return null;
    if (_dismissedLinks.contains(trimmed)) return null;
    if (!UrlValidator.isValidUrl(trimmed)) return null;
    return trimmed;
  }

  void dismissLink(String link) {
    _dismissedLinks.add(link.trim());
  }

  bool isDismissed(String link) => _dismissedLinks.contains(link.trim());
}
