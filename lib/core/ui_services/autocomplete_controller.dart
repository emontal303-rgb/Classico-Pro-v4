import 'dart:collection';

/// Pure Arabic/English autocomplete suggestion filter with ignore support
/// (mirrors legacy `ignoreSuggestion` behavior cleanly without UI coupling).
class AutocompleteSuggestionController {
  AutocompleteSuggestionController({
    Iterable<String> initialItems = const <String>[],
    Iterable<String> ignoredItems = const <String>[],
    this.maxResults = 8,
    this._onIgnoredChanged,
  }) {
    for (final String item in ignoredItems) {
      final String key = normalizeArabic(item);
      if (key.isNotEmpty) {
        _ignoredKeys.add(key);
      }
    }
    setItems(initialItems);
  }

  final int maxResults;
  final void Function(String normalizedItem, bool isIgnored)? _onIgnoredChanged;
  final List<String> _items = <String>[];
  final Set<String> _ignoredKeys = <String>{};

  UnmodifiableListView<String> get items =>
      UnmodifiableListView<String>(_items);

  UnmodifiableSetView<String> get ignoredKeys =>
      UnmodifiableSetView<String>(_ignoredKeys);

  /// Normalizes Arabic diacritics, hamza forms, ta-marbuta, and alif-maqsura
  /// so typing `قهوه` matches `قهوة` and `احمد` matches `أحمد`.
  static String normalizeArabic(String input) {
    final String lower = input.trim().toLowerCase();
    if (lower.isEmpty) {
      return '';
    }
    final String withoutDiacritics = lower.replaceAll(
      RegExp(r'[\u064B-\u065F\u0670\u0640]'),
      '',
    );
    return withoutDiacritics
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  void setItems(Iterable<String> rawItems) {
    final Set<String> seen = <String>{};
    _items.clear();
    for (final String item in rawItems) {
      final String trimmed = item.trim();
      final String key = normalizeArabic(trimmed);
      if (trimmed.isEmpty || key.isEmpty || !seen.add(key)) {
        continue;
      }
      _items.add(trimmed);
    }
  }

  void addItem(String rawItem) {
    final String trimmed = rawItem.trim();
    final String key = normalizeArabic(trimmed);
    if (trimmed.isEmpty || key.isEmpty) {
      return;
    }
    _items.removeWhere((String existing) => normalizeArabic(existing) == key);
    _items.insert(0, trimmed);
  }

  void ignoreSuggestion(String rawItem) {
    final String key = normalizeArabic(rawItem);
    if (key.isEmpty || !_ignoredKeys.add(key)) {
      return;
    }
    _onIgnoredChanged?.call(key, true);
  }

  void restoreSuggestion(String rawItem) {
    final String key = normalizeArabic(rawItem);
    if (_ignoredKeys.remove(key)) {
      _onIgnoredChanged?.call(key, false);
    }
  }

  void clearIgnored() {
    if (_ignoredKeys.isEmpty) {
      return;
    }
    final List<String> cleared = _ignoredKeys.toList(growable: false);
    _ignoredKeys.clear();
    for (final String key in cleared) {
      _onIgnoredChanged?.call(key, false);
    }
  }

  /// Returns ranked non-ignored suggestions: prefix matches first, then
  /// substring matches.
  List<String> filter(String query) {
    final String needle = normalizeArabic(query);
    final List<String> prefixMatches = <String>[];
    final List<String> containsMatches = <String>[];

    for (final String candidate in _items) {
      final String key = normalizeArabic(candidate);
      if (_ignoredKeys.contains(key)) {
        continue;
      }
      if (needle.isEmpty) {
        prefixMatches.add(candidate);
      } else if (key.startsWith(needle)) {
        prefixMatches.add(candidate);
      } else if (key.contains(needle)) {
        containsMatches.add(candidate);
      }
    }

    final List<String> combined = <String>[...prefixMatches, ...containsMatches];
    if (combined.length > maxResults) {
      return combined.sublist(0, maxResults);
    }
    return combined;
  }
}
