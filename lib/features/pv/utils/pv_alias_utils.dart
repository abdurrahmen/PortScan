import '../models/vehicle_model_spec.dart';

class PvAliasUtils {
  PvAliasUtils._();

  static const List<String> _genericWords = [
    'camion', 'benne', 'citerne', 'voiture', 'plateau', 'tracteur',
    'remorque', 'fourgon', 'malaxeur', 'frigo', 'frigorifique', 'pompe',
    'grue', 'mobile', 'semi', 'surbaissée', 'pelle', 'chargeuse',
    'niveleuse', 'rouleau', 'chariot', 'élévateur', 'vp', 'vu',
  ];

  /// Normalises a model string by:
  /// - Lowercasing
  /// - Stripping accents and punctuation
  /// - Removing generic vehicle-type words
  /// - Collapsing whitespaces
  static String normalise(String? input) {
    if (input == null) return '';
    String s = input.toLowerCase();

    // Strip accents
    const withAccents = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿ';
    const withoutAccents = 'aaaaaaceeeeiiiinooooouuuuyy';
    for (int i = 0; i < withAccents.length; i++) {
      s = s.replaceAll(withAccents[i], withoutAccents[i]);
    }

    // Strip punctuation / non-alphanumeric except space
    s = s.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');

    // Split words
    final words = s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    // Filter out generic words
    final filtered = words.where((w) => !_genericWords.contains(w)).toList();

    return filtered.join(' ').trim();
  }

  /// Finds an exact match in aliases or normalised names.
  static VehicleModelSpec? findExactMatch(
    String modelText,
    List<VehicleModelSpec> fiches,
  ) {
    final norm = normalise(modelText);
    if (norm.isEmpty) return null;

    for (final fiche in fiches) {
      if (normalise(fiche.name) == norm) return fiche;
      for (final alias in fiche.aliases) {
        if (normalise(alias) == norm) return fiche;
      }
    }
    return null;
  }

  /// Calculates token overlap score between 0.0 and 1.0.
  static double tokenOverlap(String a, String b) {
    final setA = normalise(a).split(' ').where((w) => w.isNotEmpty).toSet();
    final setB = normalise(b).split(' ').where((w) => w.isNotEmpty).toSet();
    if (setA.isEmpty || setB.isEmpty) return 0.0;

    final intersection = setA.intersection(setB);
    return intersection.length / setA.union(setB).length;
  }

  /// Suggests the top fiches by token overlap (threshold >= 0.3, max 3 results).
  static List<VehicleModelSpec> suggestFiches(
    String modelText,
    List<VehicleModelSpec> fiches, {
    int maxSuggestions = 3,
    double threshold = 0.3,
  }) {
    final norm = normalise(modelText);
    if (norm.isEmpty) return [];

    final scored = <MapEntry<VehicleModelSpec, double>>[];
    for (final fiche in fiches) {
      double maxScore = tokenOverlap(norm, fiche.name);
      for (final alias in fiche.aliases) {
        final score = tokenOverlap(norm, alias);
        if (score > maxScore) maxScore = score;
      }
      if (maxScore >= threshold) {
        scored.add(MapEntry(fiche, maxScore));
      }
    }

    scored.sort((a, b) => b.value.compareTo(a.value));
    return scored.take(maxSuggestions).map((e) => e.key).toList();
  }
}
