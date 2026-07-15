/// Shared VIN validation and normalisation, used by both the AI document
/// import pipeline and the on-device rapid-capture OCR feature.
class VinUtils {
  VinUtils._();

  /// Cleans a raw OCR/AI-extracted string into a valid 17-char VIN, or
  /// returns null if it cannot be normalised to a valid VIN.
  static String? normalise(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;

    // Take only the part before / (strips engine number suffix)
    String v = raw.split('/').first.trim().toUpperCase();

    // Remove all non-alphanumeric characters
    v = v.replaceAll(RegExp(r'[^A-Z0-9]'), '');

    // Fix common OCR substitutions — VINs never contain I, O, Q
    v = v.replaceAll('O', '0').replaceAll('I', '1').replaceAll('Q', '0');

    if (v.length != 17) return null;
    if (RegExp(r'^[0-9]').hasMatch(v)) return null; // VINs start with a letter (WMI)

    return v;
  }

  /// Scans a block of OCR text (which may contain the VIN plus surrounding
  /// label text like "VIN NO.:") and extracts the first valid-looking VIN.
  static String? extractFromText(String text) {
    // Try labelled pattern first: "VIN NO.:XXXXX" or similar
    final labelled = RegExp(
      r'VIN\s*(?:NO\.?|NUMBER)?\s*[:\.\-]?\s*([A-Z0-9]{17})',
      caseSensitive: false,
    ).firstMatch(text.toUpperCase());
    if (labelled != null) {
      final normalised = normalise(labelled.group(1));
      if (normalised != null) return normalised;
    }

    // Fall back to any bare 17-character alphanumeric sequence
    final bareMatches = RegExp(r'\b[A-Z0-9]{17}\b').allMatches(text.toUpperCase());
    for (final m in bareMatches) {
      final normalised = normalise(m.group(0));
      if (normalised != null) return normalised;
    }
    return null;
  }
}
