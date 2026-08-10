/// Utility class for string manipulation, particularly for normalization.
class StringUtils {
  StringUtils._(); // Private constructor to prevent instantiation

  /// Normalizes a string by converting it to lowercase, trimming whitespace,
  /// removing numbers, and collapsing multiple spaces.
  ///
  /// This is useful for standardizing names (e.g., vehicle names, company names,
  /// or 'navir' identifiers) to ensure consistent identification despite minor
  /// variations in input. For example:
  /// - 'Mv libra 125' -> 'mv libra'
  /// - 'MV libra'     -> 'mv libra'
  /// - 'Libra'        -> 'libra'
  /// - 'libra'        -> 'libra'
  /// - '  Test  Name  123 ' -> 'test name'
  static String normalizeName(String name) {
    // 1. Convert to lowercase
    String normalized = name.toLowerCase();

    // 2. Trim leading/trailing whitespace
    normalized = normalized.trim();

    // 3. Remove numbers (digits 0-9)
    normalized = normalized.replaceAll(RegExp(r'[0-9]'), '');

    // 4. Replace multiple spaces with a single space
    normalized = normalized.replaceAll(RegExp(r'\s+'), ' ');

    // 5. Trim again in case removing numbers/spaces created new leading/trailing spaces
    normalized = normalized.trim();

    return normalized;
  }
}
