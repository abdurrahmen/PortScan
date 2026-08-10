import 'dart:math';

/// Utility class for normalizing vessel/navire names by stripping
/// common maritime prefixes (MV, M/V, MS, MT, etc.), voyage numbers (e.g., 125, V.125, VOY 125),
/// special characters, extra spaces, and casing inconsistencies.
class VesselNormalizer {
  VesselNormalizer._();

  /// Normalizes a vessel name string for comparison and deduplication.
  ///
  /// Examples:
  /// - "Mv libra 125" -> "libra"
  /// - "MV libra"     -> "libra"
  /// - "Libra"        -> "libra"
  /// - "libra"        -> "libra"
  /// - "M/V LIBRA - VOY 42" -> "libra"
  static String normalize(String rawName) {
    if (rawName.trim().isEmpty) return '';

    String cleaned = rawName.trim().toLowerCase();

    // 1. Remove accents / diacritics
    cleaned = _removeAccents(cleaned);

    // 2. Strip common maritime prefixes (MV, M/V, M.V., MS, M/S, MT, M/T, SS, S.S., RV, R/V, RORO, RO-RO, NAVIRE, SHIP, BOAT)
    final prefixRegex = RegExp(
      r'^(m\/?v\.?|m\/?s\.?|m\/?t\.?|s\/?s\.?|r\/?v\.?|ro-?ro\s*|ship|navire|b\/m)\s+',
      caseSensitive: false,
    );
    cleaned = cleaned.replaceAll(prefixRegex, '');

    // 3. Strip voyage / trip indicators and trailing numbers
    // E.g. " 125", " - 125", " v.125", " voy 125", " voyage 42", " #12"
    final voyageSuffixRegex = RegExp(
      r'[\s\-_,#]+(voy\.?|voyage|v\.?|trip|no\.?|#)?\s*\d+\s*$',
      caseSensitive: false,
    );
    cleaned = cleaned.replaceAll(voyageSuffixRegex, '');

    // 4. Remove special characters (keep letters, digits, spaces)
    cleaned = cleaned.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');

    // 5. Collapse internal whitespace and trim
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

    return cleaned;
  }

  /// Removes accents from characters (e.g., é -> e).
  static String _removeAccents(String str) {
    const withDia = 'ÀÁÂÃÄÅàáâãäåÒÓÔÕÖØòóôõöøÈÉÊËèéêëÇçÌÍÎÏìíîïÙÚÛÜùúûüÝýÿÑñ';
    const noDia   = 'AAAAAAaaaaaaOOOOOOooooooEEEEeeeeCcIIIIiiiiUUUUuuuuYyyNn';
    for (int i = 0; i < withDia.length; i++) {
      str = str.replaceAll(withDia[i], noDia[i]);
    }
    return str;
  }
}

/// Helper class to search and match candidate vessels against a scanned or user-entered vessel name.
class VesselMatcher {
  VesselMatcher._();

  /// Finds the best matching vessel object from a list of [candidates].
  ///
  /// Uses a multi-stage strategy:
  /// 1. Exact normalized match.
  /// 2. Substring / token containment match (for minor differences).
  /// 3. Fuzzy Levenshtein similarity (with configurable [threshold], default 0.80).
  ///
  /// Returns `null` if no candidate meets the threshold.
  static T? findMatch<T>({
    required String scannedName,
    required List<T> candidates,
    required String Function(T item) nameExtractor,
    double threshold = 0.80,
  }) {
    if (scannedName.trim().isEmpty || candidates.isEmpty) return null;

    final normScanned = VesselNormalizer.normalize(scannedName);
    if (normScanned.isEmpty) return null;

    // Stage 1: Exact match on normalized names
    for (final candidate in candidates) {
      final normCandidate = VesselNormalizer.normalize(nameExtractor(candidate));
      if (normCandidate == normScanned) {
        return candidate;
      }
    }

    // Stage 2: Token containment match (if length >= 3)
    if (normScanned.length >= 3) {
      for (final candidate in candidates) {
        final normCandidate = VesselNormalizer.normalize(nameExtractor(candidate));
        if (normCandidate.length >= 3) {
          if (normCandidate == normScanned ||
              normCandidate.contains(normScanned) ||
              normScanned.contains(normCandidate)) {
            final lenDiff = (normCandidate.length - normScanned.length).abs();
            if (lenDiff <= 5) {
              return candidate;
            }
          }
        }
      }
    }

    // Stage 3: Levenshtein distance fuzzy matching
    T? bestMatch;
    double maxSimilarity = 0.0;

    for (final candidate in candidates) {
      final normCandidate = VesselNormalizer.normalize(nameExtractor(candidate));
      final sim = calculateSimilarity(normScanned, normCandidate);
      if (sim > maxSimilarity && sim >= threshold) {
        maxSimilarity = sim;
        bestMatch = candidate;
      }
    }

    return bestMatch;
  }

  /// Calculates similarity between two strings (1.0 = identical, 0.0 = completely different).
  static double calculateSimilarity(String s1, String s2) {
    if (s1 == s2) return 1.0;
    if (s1.isEmpty || s2.isEmpty) return 0.0;

    final distance = _levenshteinDistance(s1, s2);
    final maxLength = max(s1.length, s2.length);
    return 1.0 - (distance / maxLength.toDouble());
  }

  static int _levenshteinDistance(String s1, String s2) {
    if (s1 == s2) return 0;
    if (s1.isEmpty) return s2.length;
    if (s2.isEmpty) return s1.length;

    List<int> v0 = List<int>.generate(s2.length + 1, (i) => i);
    List<int> v1 = List<int>.filled(s2.length + 1, 0);

    for (int i = 0; i < s1.length; i++) {
      v1[0] = i + 1;
      for (int j = 0; j < s2.length; j++) {
        int cost = (s1[i] == s2[j]) ? 0 : 1;
        v1[j + 1] = [
          v1[j] + 1,
          v0[j + 1] + 1,
          v0[j] + cost,
        ].reduce((a, b) => a < b ? a : b);
      }
      for (int j = 0; j <= s2.length; j++) {
        v0[j] = v1[j];
      }
    }
    return v1[s2.length];
  }
}
