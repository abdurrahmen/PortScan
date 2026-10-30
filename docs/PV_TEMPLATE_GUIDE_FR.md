# Guide de Préparation du Modèle Word pour le PV d'Expertise (Annexe VII)

Ce guide explique pas à pas comment préparer le fichier Word officiel (`pv_template.docx`) pour permettre la génération automatique des Procès-Verbaux (PV) d'expertise en un clic.

---

## 1. Principe Général

1. Ouvrez votre modèle de PV habituel dans **Microsoft Word** (ou LibreOffice Writer).
2. Conservez **tout le texte fixe existant** :
   - L'en-tête officiel en arabe et en français.
   - Votre nom, titre d'expert agréé et références d'agrément (Mines).
   - Le paragraphe légal officiel.
   - Les mentions légales et la phrase « (1) : Barrer la mention inutile ».
   - Vos images de **signature** et de **cachet** (elles restent telles quelles dans le document Word).
3. Remplacez chaque valeur tapée à la main par la balise correspondante du tableau ci-dessous.
4. Enregistrez le document sous le nom **`pv_template.docx`** (au format Word `.docx`, et non `.doc`).

---

## 2. Tableau des Balises Disponibles

### A. Informations Générales du PV
| Champ | Balise exacte à insérer | Exemple d'emplacement |
|---|---|---|
| N° du PV | `{{ pv_number }}` | En-tête « N° : ... » |
| Date du PV | `{{ pv_date }}` | À insérer aux 3 endroits voulus (en haut, « Du : », signature) |
| Lieu de l'expertise | `{{ lieu_expertise }}` | « Fait à : ... » |
| Propriétaire | `{{ owner_name }}` | « Nom du propriétaire : ... » |
| Documents présentés | `{{ documents_presentes }}` | Ligne suivant le paragraphe légal |
| Immatriculation | `{{ immatriculation }}` | « N° d'immatriculation » |
| 1ère mise en circulation | `{{ date_mise_en_circulation }}` | « Date de 1ère mise en circ. » |
| Kilométrage | `{{ kilometrage }}` | « Kilométrage » |
| Couleur | `{{ couleur }}` | « Couleur » |
| État du véhicule | `{{ etat_vehicule }}` | « État » (imprime NEUF ou OCCASION) |
| Ligne année production | `{{ annee_production }}` | Ligne « ANNEE DE PRODUCTION ... » |
| Ville de signature | `{{ ville_signature }}` | « Fait à [ville], le ... » |

### B. Numéro de Châssis (VIN)
| Champ | Balise | Description |
|---|---|---|
| VIN complet (17 car.) | `{{ vin }}` | Le numéro complet sans espace |
| Type « Mines » (9 premiers car.) | `{{ vin_type_mines }}` | Les 9 premiers caractères du VIN |
| Section (8 derniers car.) | `{{ vin_section }}` | Les 8 derniers caractères du VIN |

### C. Mentions Barrées Automatiquement
Dans la phrase relative aux transformations et à la conformité, insérez exactement ces balises avec le préfixe **`r `** (run Word avec barré automatique) :

```text
Le véhicule {{r mention_a_subi }} {{r mention_na_pas_subi }} de transformation.
Le véhicule {{r mention_conforme }} {{r mention_non_conforme }} aux spécifications.
```
*Le système barrera automatiquement la mention inutile selon les choix cochés dans l'application.*

### D. Sigle et Commentaires
| Champ | Balise | Description |
|---|---|---|
| Sigles constructeur | `{{ sigle_constructeur }}` | « ABSENCE DU SIGLE DU CONSTRUCTEUR » ou autre |
| Commentaires et avis | `{{ commentaires }}` | Bloc de texte multiligne d'avis d'expertise |

### E. Fiche Modèle (25 Caractéristiques Techniques)
Placez ces balises dans le tableau d'identification technique du modèle :

#### Identification :
- Constructeur : `{{ constructeur }}`
- Marque : `{{ marque }}`
- Genre : `{{ genre }}`
- Type : `{{ type_commercial }}`
- Carrosserie : `{{ carrosserie }}`
- Puissance administrative (CV) : `{{ puissance_cv }}`
- Places assises : `{{ places_assises }}`
- Places debout : `{{ places_debout }}`
- Nombre d'essieux / roues : `{{ essieux_roues }}`
- Emplacement roues motrices : `{{ roues_motrices }}`

#### Dimensions et Poids :
- Longueur hors tout (m) : `{{ longueur }}`
- Largeur hors tout (m) : `{{ largeur }}`
- Hauteur hors tout (m) : `{{ hauteur }}`
- Poids du véhicule (PTAC) : `{{ ptac }}`
- PTRA : `{{ ptra }}`
- Charge utile (CU) : `{{ charge_utile }}`

#### Moteur :
- Moteur de type : `{{ moteur_type }}`
- Genre moteur : `{{ moteur_genre }}`
- Nombre de cylindres : `{{ nb_cylindres }}`
- Cylindrée (cm3) : `{{ cylindree }}`
- Carburant utilisé : `{{ carburant }}`
- Alimentation : `{{ alimentation }}`

#### Transmission :
- Boîte à vitesse : `{{ boite_vitesse }}`
- Transmission boîte/roues : `{{ transmission }}`

---

## 3. Page 2 : Grille de 4 Photos

1. Insérez un **saut de page manuel** (Ctrl+Entrée) avant la page 2 pour garantir que le document fasse exactement 2 pages.
2. Créez un tableau **2 lignes × 2 colonnes** occupant la page 2.
3. Insérez une balise par cellule :
   - Case 1 (Haut Gauche) : `{{ photo_km }}` (Compteur kilométrique ou arrière si neuf)
   - Case 2 (Haut Droite) : `{{ photo_chassis }}` (Frappe à froid du châssis / VIN)
   - Case 3 (Bas Gauche) : `{{ photo_plaque }}` (Plaque constructeur)
   - Case 4 (Bas Droite) : `{{ photo_exterior }}` (Vue d'ensemble extérieure)

---

## 4. Règles Cruciales à Respecter

- **Tapez les balises au clavier d'un seul trait** : ne collez pas de texte fragmenté qui risquerait de diviser la balise en plusieurs morceaux invisibles dans le fichier Word.
- **Accolades et espaces** : respectez scrupuleusement la casse et l'espace `{{ nom_balise }}`.
- **Pas de zones de texte flottantes** pour les balises : insérez-les dans les paragraphes normaux ou cellules de tableau.
- Les champs laissés vides s'imprimeront automatiquement avec le symbole « `//` ».

---

## 5. Validation en 10 Secondes

Une fois votre fichier `pv_template.docx` enregistré dans le dossier `templates/` du service, le développeur vérifie immédiatement le modèle via l'adresse de vérification du serveur (`GET /pv-template-check`) :
- `unknown_tags` doit afficher `[]` (aucune faute de frappe).
- `missing_tags` liste les balises éventuellement omises.
