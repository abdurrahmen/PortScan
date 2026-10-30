/// Model representing a technical specification sheet (Fiche Modèle)
/// entered once per model and reused across PVs.
class VehicleModelSpec {
  final String id;
  final String companyId;
  final String name;
  final List<String> aliases;
  final Map<String, String> specs;
  final DateTime createdAt;
  final DateTime updatedAt;

  VehicleModelSpec({
    required this.id,
    required this.companyId,
    required this.name,
    this.aliases = const [],
    this.specs = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  factory VehicleModelSpec.fromRow(Map<String, dynamic> row) {
    final rawAliases = row['aliases'];
    List<String> parsedAliases = [];
    if (rawAliases is List) {
      parsedAliases = rawAliases.map((e) => e.toString()).toList();
    }

    final rawSpecs = row['specs'];
    Map<String, String> parsedSpecs = {};
    if (rawSpecs is Map) {
      for (final entry in rawSpecs.entries) {
        if (entry.value != null) {
          parsedSpecs[entry.key.toString()] = entry.value.toString();
        }
      }
    }

    return VehicleModelSpec(
      id: row['id'] as String,
      companyId: row['company_id'] as String,
      name: row['name'] as String? ?? 'Sans nom',
      aliases: parsedAliases,
      specs: parsedSpecs,
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(row['updated_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  VehicleModelSpec copyWith({
    String? id,
    String? companyId,
    String? name,
    List<String>? aliases,
    Map<String, String>? specs,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return VehicleModelSpec(
      id: id ?? this.id,
      companyId: companyId ?? this.companyId,
      name: name ?? this.name,
      aliases: aliases ?? this.aliases,
      specs: specs ?? this.specs,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
