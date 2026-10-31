"""PV Field definitions and constants for portscan-report-service.

Matches lib/features/pv/models/pv_fields.dart exactly.
"""

# The 25 technical spec keys stored in vehicle_model_specs.specs
SPEC_KEYS = [
    # Identification (11)
    "constructeur",
    "marque",
    "genre",
    "type_commercial",
    "carrosserie",
    "puissance_cv",
    "places_assises",
    "places_debout",
    "essieux_roues",
    "roues_motrices",
    "annee_production",
    # Dimensions et poids (6)
    "longueur",
    "largeur",
    "hauteur",
    "ptac",
    "ptra",
    "charge_utile",
    # Moteur (6)
    "moteur_type",
    "moteur_genre",
    "nb_cylindres",
    "cylindree",
    "carburant",
    "alimentation",
    # Transmission (2)
    "boite_vitesse",
    "transmission",
]

# Required single-value text keys for PV context
TEXT_KEYS = [
    "pv_number",
    "pv_date",
    "lieu_expertise",
    "ville_signature",
    "owner_name",
    "couleur",
    "etat_vehicule",
    "documents_presentes",
    "sigle_constructeur",
]

# Optional text keys (printed as // when blank)
OPTIONAL_TEXT_KEYS = [
    "immatriculation",
    "date_mise_en_circulation",
    "kilometrage",
]

# The 4 photo slots on Page 2
PHOTO_SLOTS = [
    "km",
    "chassis",
    "plaque",
    "exterior",
]
