class PvReport {
  final String id;
  final String companyId;
  final String sourceType; // 'inspection' or 'reserve'
  final String sourceId;
  final String? vin;
  final String pvNumber;
  final String? modelSpecId;
  final Map<String, dynamic> fields;
  final Map<String, dynamic> photos;
  final String? pdfPath;
  final String? generatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PvReport({
    required this.id,
    required this.companyId,
    required this.sourceType,
    required this.sourceId,
    this.vin,
    required this.pvNumber,
    this.modelSpecId,
    required this.fields,
    this.photos = const {},
    this.pdfPath,
    this.generatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  String get ownerName => fields['owner_name'] as String? ?? '';
  String get dateExpertise => fields['pv_date'] as String? ?? '';
  String get modelName =>
      fields['type_commercial'] as String? ??
      fields['marque'] as String? ??
      fields['genre_marque_type'] as String? ??
      fields['model'] as String? ??
      '';

  factory PvReport.fromMap(Map<String, dynamic> map) {
    return PvReport(
      id: map['id'] as String,
      companyId: map['company_id'] as String,
      sourceType: map['source_type'] as String,
      sourceId: map['source_id'] as String,
      vin: map['vin'] as String?,
      pvNumber: map['pv_number'] as String,
      modelSpecId: map['model_spec_id'] as String?,
      fields: map['fields'] is Map<String, dynamic>
          ? map['fields'] as Map<String, dynamic>
          : (map['fields'] is Map ? Map<String, dynamic>.from(map['fields'] as Map) : {}),
      photos: map['photos'] is Map<String, dynamic>
          ? map['photos'] as Map<String, dynamic>
          : (map['photos'] is Map ? Map<String, dynamic>.from(map['photos'] as Map) : {}),
      pdfPath: map['pdf_path'] as String?,
      generatedBy: map['generated_by'] as String?,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'company_id': companyId,
      'source_type': sourceType,
      'source_id': sourceId,
      'vin': vin,
      'pv_number': pvNumber,
      'model_spec_id': modelSpecId,
      'fields': fields,
      'photos': photos,
      'pdf_path': pdfPath,
      'generated_by': generatedBy,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}
