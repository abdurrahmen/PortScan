/// PV Field registry and specification fields for Procès-Verbal d'Expertise.
///
/// Single source of truth: the keys here match the JSONB keys in
/// `vehicle_model_specs.specs`, the JSON keys sent to the report service,
/// and the `{{tag}}` placeholders in the Word template.
library pv_fields;

enum PvSection {
  identification('Identification'),
  dimensions('Dimensions et poids'),
  moteur('Moteur'),
  transmission('Transmission');

  final String label;
  const PvSection(this.label);
}

class PvField {
  const PvField(this.key, this.label, this.section, [this.example = '']);

  /// Key used in DB specs JSONB, service API payload, and {{tag}} in Word.
  final String key;

  /// French label as printed on the official PV.
  final String label;

  /// Section category.
  final PvSection section;

  /// Example format convention hint (never saved as real value).
  final String example;
}

/// Helper that cleans up blanks and strips literal '//' so they are stored as empty strings.
String normBlank(String? val) {
  if (val == null) return '';
  final trimmed = val.trim();
  if (trimmed == '//' || trimmed == '/' || trimmed == '-') return '';
  return trimmed;
}

/// Exactly 25 vehicle model technical specification fields.
const List<PvField> kPvSpecFields = [
  // ── Identification (11) ──────────────────────────────────────────────────
  PvField('constructeur', 'Constructeur', PvSection.identification, 'KIA -KOREA DE SUD'),
  PvField('marque', 'Marque', PvSection.identification, 'KIA'),
  PvField('genre', 'Genre', PvSection.identification, 'VP'),
  PvField('type_commercial', 'Type commercial', PvSection.identification, 'K5-G3412'),
  PvField('carrosserie', 'Carrosserie', PvSection.identification, 'CITO'),
  PvField('puissance_cv', 'Puissance administrative (CV)', PvSection.identification, '10CV'),
  PvField('places_assises', 'Places assises', PvSection.identification, '05'),
  PvField('places_debout', 'Places debout', PvSection.identification, ''),
  PvField('essieux_roues', 'Nombre d\'essieux/roues', PvSection.identification, '02'),
  PvField('roues_motrices', 'Emplacement des roues motrices', PvSection.identification, 'AVANT'),
  PvField('annee_production', 'Année de production', PvSection.identification, '2024'),

  // ── Dimensions et poids (6) ──────────────────────────────────────────────
  PvField('longueur', 'Longueur hors tout (m)', PvSection.dimensions, '4.90'),
  PvField('largeur', 'Largeur hors tout (m)', PvSection.dimensions, '1.86'),
  PvField('hauteur', 'Hauteur hors tout (m)', PvSection.dimensions, '1.44'),
  PvField('ptac', 'Poids du véhicule (PTAC)', PvSection.dimensions, '1805'),
  PvField('ptra', 'Poids total roulant autorisé (PTRA)', PvSection.dimensions, ''),
  PvField('charge_utile', 'Charge utile (CU)', PvSection.dimensions, '465'),

  // ── Moteur (6) ───────────────────────────────────────────────────────────
  PvField('moteur_type', 'Moteur de type', PvSection.moteur, '1.6TGI/180CH'),
  PvField('moteur_genre', 'Genre (moteur)', PvSection.moteur, 'EN LIGNE'),
  PvField('nb_cylindres', 'Nombre de cylindres', PvSection.moteur, '04'),
  PvField('cylindree', 'Cylindrée (cm3)', PvSection.moteur, '1598CC'),
  PvField('carburant', 'Carburant utilisé', PvSection.moteur, 'ESS'),
  PvField('alimentation', 'Mode d\'alimentation du moteur', PvSection.moteur, 'INJECTION'),

  // ── Transmission (2) ─────────────────────────────────────────────────────
  PvField('boite_vitesse', 'Boîte à vitesse', PvSection.transmission, 'BVA'),
  PvField('transmission', 'Type de transmission boîte de vitesse/roues', PvSection.transmission, 'CARDANT AVANT'),
];

/// Non-spec per-PV keys (entered or calculated per PV, not part of a fiche).
const List<String> kPvKeys = [
  'pv_number',
  'pv_date',
  'lieu_expertise',
  'ville_signature',
  'owner_name',
  'immatriculation',
  'date_mise_en_circulation',
  'kilometrage',
  'couleur',
  'etat_vehicule',
  'vin',
  'documents_presentes',
  'a_subi_transformation',
  'conforme',
  'sigle_constructeur',
  'commentaires',
];

/// Initial defaults used before any PV is saved in the company.
abstract final class PvInitialDefaults {
  static const String lieuExpertise = 'JIJEL';
  static const String villeSignature = 'MEDEA';
  static const String documentsPresentes = 'BL-FACTURE-CARTE GRISE-CONTROLE TECHNIQUE';
  static const String sigleConstructeur = 'ABSENCE DU SIGLE DU CONSTRUCTEUR';
  static const bool aSubiTransformation = false;
  static const bool conforme = true;
  static const String commentaires =
      "Cas selon notre avis comportant éléments d'identification conforme, caractéristiques techniques concordantes avec véhicule en notant que ce cas est importé (- 3ans) avec documents spécifique a ce pays . ;.";
}

// ignore: camel_case_types
typedef kPvInitialDefaults = PvInitialDefaults;
