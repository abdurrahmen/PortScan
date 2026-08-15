class Company {
  final String id;
  final String name;
  final String joinCode;
  final String? geminiApiKey;
  final String? mistralApiKey;
  final String? groqApiKey;
  final String timezone;
  final String locale;
  final DateTime createdAt;

  Company({
    required this.id,
    required this.name,
    required this.joinCode,
    this.geminiApiKey,
    this.mistralApiKey,
    this.groqApiKey,
    this.timezone = 'Africa/Algiers',
    this.locale = 'fr_DZ',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  factory Company.fromJson(Map<String, dynamic> json) {
    return Company(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      joinCode: json['join_code'] as String? ?? '',
      geminiApiKey: json['gemini_api_key'] as String? ?? json['mistral_api_key'] as String?,
      mistralApiKey: json['mistral_api_key'] as String? ?? json['gemini_api_key'] as String?,
      groqApiKey: json['groq_api_key'] as String?,
      timezone: json['timezone'] as String? ?? 'Africa/Algiers',
      locale: json['locale'] as String? ?? 'fr_DZ',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'join_code': joinCode,
      'gemini_api_key': geminiApiKey,
      'mistral_api_key': mistralApiKey,
      'groq_api_key': groqApiKey,
      'timezone': timezone,
      'locale': locale,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
