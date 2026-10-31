import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/utils/file_download_helper.dart';

import '../../../core/responsive/responsive_layout.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../core/widgets/ps_button.dart';
import '../../../core/widgets/ps_card.dart';
import '../../../core/widgets/ps_empty_state.dart';
import '../../../core/widgets/ps_input.dart';
import '../../../data/models.dart';
import '../data/pv_report_repository.dart';
import '../data/pv_service_client.dart';
import '../data/vehicle_model_spec_repository.dart';
import '../models/pv_fields.dart';
import '../models/pv_photo_pool.dart';
import '../models/pv_report.dart';
import '../models/vehicle_model_spec.dart';
import '../utils/pv_alias_utils.dart';

class GeneratePvScreen extends ConsumerStatefulWidget {
  final Vehicle vehicle;
  final String sourceType; // 'inspection' or 'reserve'
  final String sourceId;
  final List<String> photoUrls;
  final Map<String, dynamic>? photoMap;
  final PvReport? existingPv;
  final int? initialKm;
  final String? initialColor;

  const GeneratePvScreen({
    super.key,
    required this.vehicle,
    required this.sourceType,
    required this.sourceId,
    this.photoUrls = const [],
    this.photoMap,
    this.existingPv,
    this.initialKm,
    this.initialColor,
  });

  @override
  ConsumerState<GeneratePvScreen> createState() => _GeneratePvScreenState();
}

class _GeneratePvScreenState extends ConsumerState<GeneratePvScreen> {
  final _formKey = GlobalKey<FormState>();

  // Dossier & identification
  late final TextEditingController _pvNumberCtrl;
  late final TextEditingController _lieuExpertiseCtrl;
  late final TextEditingController _villeSignatureCtrl;
  DateTime _dateExpertise = DateTime.now();
  DateTime _dateSignature = DateTime.now();

  // Vehicle & Owner
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _vinCtrl;
  late final TextEditingController _couleurCtrl;
  late final TextEditingController _kmCtrl;
  String _etatVehicule = 'Occasion'; // 'Occasion' or 'Neuf'

  // Conclusions
  late final TextEditingController _documentsPresentesCtrl;
  late final TextEditingController _sigleConstructeurCtrl;
  bool _aSubiTransformation = false;
  bool _conforme = true;
  late final TextEditingController _commentairesCtrl;

  // 25 Technical specs
  final Map<String, TextEditingController> _specControllers = {};
  VehicleModelSpec? _selectedFiche;
  VehicleModelSpec? _suggestedFiche;
  bool _saveAsNewFiche = false;

  // Photo pool
  late PvPhotoPool _photoPool;

  // Duplicate VIN detection
  PvReport? _existingVinPv;

  // State
  bool _isGenerating = false;
  bool _isReadingAiPhotos = false;

  @override
  void initState() {
    super.initState();
    _initFormControllers();
    _initPhotoPool();
    _checkDuplicateVin();
    _matchModelSpec();
  }

  void _initFormControllers() {
    final existingFields = widget.existingPv?.fields ?? {};

    // Suggest default PV number
    final shortVin = widget.vehicle.vin.length >= 6
        ? widget.vehicle.vin.substring(widget.vehicle.vin.length - 6)
        : widget.vehicle.vin;
    final defaultPvNum = existingFields['pv_number'] as String? ??
        'PV-${DateTime.now().year}-$shortVin';

    _pvNumberCtrl = TextEditingController(text: defaultPvNum);
    _lieuExpertiseCtrl = TextEditingController(
      text: existingFields['lieu_expertise'] as String? ?? PvInitialDefaults.lieuExpertise,
    );
    _villeSignatureCtrl = TextEditingController(
      text: existingFields['ville_signature'] as String? ?? PvInitialDefaults.villeSignature,
    );

    _ownerCtrl = TextEditingController(
      text: existingFields['owner_name'] as String? ?? widget.vehicle.ownerName ?? '',
    );
    _vinCtrl = TextEditingController(
      text: existingFields['vin'] as String? ?? widget.vehicle.vin,
    );
    _couleurCtrl = TextEditingController(
      text: existingFields['couleur'] as String? ?? widget.initialColor ?? '',
    );

    final kmVal = existingFields['kilometrage'] ?? widget.initialKm;
    _kmCtrl = TextEditingController(
      text: kmVal != null ? kmVal.toString() : '',
    );
    _etatVehicule = existingFields['etat_vehicule'] as String? ??
        (widget.initialKm == 0 ? 'Neuf' : 'Occasion');

    _documentsPresentesCtrl = TextEditingController(
      text: existingFields['documents_presentes'] as String? ??
          PvInitialDefaults.documentsPresentes,
    );
    _sigleConstructeurCtrl = TextEditingController(
      text: existingFields['sigle_constructeur'] as String? ??
          PvInitialDefaults.sigleConstructeur,
    );
    _aSubiTransformation =
        existingFields['a_subi_transformation'] as bool? ?? PvInitialDefaults.aSubiTransformation;
    _conforme = existingFields['conforme'] as bool? ?? PvInitialDefaults.conforme;
    _commentairesCtrl = TextEditingController(
      text: existingFields['commentaires'] as String? ?? PvInitialDefaults.commentaires,
    );

    // Initialise 25 specs
    for (final field in kPvSpecFields) {
      final existingVal = existingFields[field.key] as String? ?? '';
      _specControllers[field.key] = TextEditingController(
        text: existingVal == '//' ? '' : existingVal,
      );
    }

    // Default type_commercial to vehicle model if empty
    if (_specControllers['type_commercial'] != null &&
        _specControllers['type_commercial']!.text.isEmpty &&
        widget.vehicle.model.isNotEmpty) {
      _specControllers['type_commercial']!.text = widget.vehicle.model;
    }
  }

  void _initPhotoPool() {
    final isNeuf = _etatVehicule == 'Neuf';
    if (widget.photoMap != null && widget.photoMap!.isNotEmpty) {
      _photoPool = PvPhotoPool.fromPhotoMap(widget.photoMap!, isNeuf: isNeuf);
    } else {
      _photoPool = PvPhotoPool.fromUrls(widget.photoUrls, isNeuf: isNeuf);
    }

    // If restoring an existing PV snapshot, restore assigned photos and rotations
    if (widget.existingPv != null && widget.existingPv!.photos.isNotEmpty) {
      final savedPhotos = widget.existingPv!.photos;
      savedPhotos.forEach((slotKey, slotData) {
        if (_photoPool.slots.containsKey(slotKey) && slotData is Map) {
          final path = slotData['path'] as String?;
          final rot = slotData['rotation'] as int? ?? 0;
          if (path != null) {
            _photoPool.slots[slotKey]!.selectedPhotoUrl = path;
            _photoPool.slots[slotKey]!.rotation = rot;
          }
        }
      });
    }
  }

  Future<void> _checkDuplicateVin() async {
    final repo = ref.read(pvReportRepositoryProvider);
    if (repo == null) return;
    try {
      final existing = await repo.getByVin(widget.vehicle.vin);
      if (mounted) {
        setState(() {
          // Only show banner if it's not the same PV we're regenerating
          if (existing != null && (widget.existingPv == null || existing.id != widget.existingPv!.id)) {
            _existingVinPv = existing;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _matchModelSpec() async {
    // If editing existing PV with modelSpecId
    final specRepo = ref.read(vehicleModelSpecRepositoryProvider);
    if (specRepo == null) return;

    try {
      final allSpecs = await specRepo.list();
      if (widget.existingPv?.modelSpecId != null) {
        final match = allSpecs.where((s) => s.id == widget.existingPv!.modelSpecId).firstOrNull;
        if (match != null && mounted) {
          setState(() => _selectedFiche = match);
          return;
        }
      }

      // Auto-match by vehicle model
      final exactMatch = PvAliasUtils.findExactMatch(widget.vehicle.model, allSpecs);
      if (exactMatch != null && mounted) {
        setState(() {
          _selectedFiche = exactMatch;
          _applyFicheSpecs(exactMatch);
        });
        return;
      }

      // Suggest top overlapping fiche
      final suggestions = PvAliasUtils.suggestFiches(widget.vehicle.model, allSpecs);
      if (suggestions.isNotEmpty && mounted) {
        setState(() {
          _suggestedFiche = suggestions.first;
        });
      }
    } catch (_) {}
  }

  void _applyFicheSpecs(VehicleModelSpec fiche) {
    for (final field in kPvSpecFields) {
      if (fiche.specs.containsKey(field.key)) {
        _specControllers[field.key]?.text = fiche.specs[field.key] ?? '';
      }
    }
  }

  @override
  void dispose() {
    _pvNumberCtrl.dispose();
    _lieuExpertiseCtrl.dispose();
    _villeSignatureCtrl.dispose();
    _ownerCtrl.dispose();
    _vinCtrl.dispose();
    _couleurCtrl.dispose();
    _kmCtrl.dispose();
    _documentsPresentesCtrl.dispose();
    _sigleConstructeurCtrl.dispose();
    _commentairesCtrl.dispose();
    for (final ctrl in _specControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d/$m/${dt.year}';
  }

  Future<void> _selectDate(BuildContext context, bool isExpertise) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isExpertise ? _dateExpertise : _dateSignature,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        if (isExpertise) {
          _dateExpertise = picked;
        } else {
          _dateSignature = picked;
        }
      });
    }
  }

  Future<void> _runAiPhotoAnalysis() async {
    if (_photoPool.availablePhotos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune photo disponible pour l\'analyse IA.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    setState(() => _isReadingAiPhotos = true);

    try {
      final gemini = GeminiService();
      final imageParts = <Map<String, dynamic>>[];

      // Download up to 3 candidate photos to send to Gemini
      for (final photo in _photoPool.availablePhotos.take(3)) {
        try {
          final res = await http.get(Uri.parse(photo.url)).timeout(const Duration(seconds: 15));
          if (res.statusCode == 200) {
            imageParts.add({
              'bytes': res.bodyBytes,
              'mime': 'image/jpeg',
            });
          }
        } catch (_) {}
      }

      if (imageParts.isEmpty) {
        throw Exception('Impossible de télécharger les photos pour l\'analyse.');
      }

      final result = await gemini.extractPvPhotosData(imageParts: imageParts);
      final km = result['kilometrage'] as int?;
      final color = result['couleur'] as String?;
      final vin = result['vin'] as String?;

      if (mounted) {
        setState(() {
          if (km != null && _kmCtrl.text.isEmpty) {
            _kmCtrl.text = km.toString();
          }
          if (color != null && color.isNotEmpty && _couleurCtrl.text.isEmpty) {
            _couleurCtrl.text = color.toUpperCase();
          }
          if (vin != null && vin.length == 17 && _vinCtrl.text.isEmpty) {
            _vinCtrl.text = vin.toUpperCase();
          }
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Données extraites des photos par IA avec succès !'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Analyse photo : ${e.toString()}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isReadingAiPhotos = false);
    }
  }

  void _fillWithTestData() {
    setState(() {
      final randSuffix = (DateTime.now().millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
      _pvNumberCtrl.text = 'PV-${DateTime.now().year}-$randSuffix';
      _lieuExpertiseCtrl.text = PvInitialDefaults.lieuExpertise;
      _villeSignatureCtrl.text = PvInitialDefaults.villeSignature;

      _ownerCtrl.text = widget.vehicle.ownerName?.trim().isNotEmpty == true
          ? widget.vehicle.ownerName!.trim().toUpperCase()
          : 'BENALI MOHAMED';

      final cleanVin = widget.vehicle.vin.replaceAll(RegExp(r'\s+'), '').toUpperCase();
      if (cleanVin.length == 17) {
        _vinCtrl.text = cleanVin;
      } else if (cleanVin.isNotEmpty) {
        _vinCtrl.text = cleanVin.padRight(17, 'X');
      } else {
        _vinCtrl.text = 'KNAG3412BRA313749';
      }

      _couleurCtrl.text = _couleurCtrl.text.trim().isNotEmpty
          ? _couleurCtrl.text.trim().toUpperCase()
          : (widget.initialColor?.isNotEmpty == true ? widget.initialColor!.toUpperCase() : 'NOIR BRILLANT');

      _kmCtrl.text = _kmCtrl.text.trim().isNotEmpty
          ? _kmCtrl.text.trim()
          : (widget.initialKm != null && widget.initialKm! > 0 ? widget.initialKm.toString() : '45210');

      _etatVehicule = 'Occasion';
      _documentsPresentesCtrl.text = PvInitialDefaults.documentsPresentes;
      _sigleConstructeurCtrl.text = PvInitialDefaults.sigleConstructeur;
      _aSubiTransformation = false;
      _conforme = true;
      _commentairesCtrl.text = PvInitialDefaults.commentaires;

      final modelName = widget.vehicle.model.trim().isNotEmpty
          ? widget.vehicle.model.trim().toUpperCase()
          : 'SPORTAGE 1.6 T-GDI';

      final dummySpecs = <String, String>{
        'constructeur': 'KIA MOTORS CORPORATION',
        'marque': 'KIA',
        'genre': 'VP',
        'type_commercial': modelName,
        'carrosserie': 'BREAK / CI',
        'puissance_cv': '08 CV',
        'places_assises': '05',
        'places_debout': '',
        'essieux_roues': '02 / 04',
        'roues_motrices': 'AVANT (4X2)',
        'annee_production': '2023',
        'longueur': '4.51',
        'largeur': '1.86',
        'hauteur': '1.65',
        'ptac': '2140',
        'ptra': '3640',
        'charge_utile': '550',
        'moteur_type': 'G4FP TURBO',
        'moteur_genre': 'EN LIGNE (4 CYL)',
        'nb_cylindres': '04',
        'cylindree': '1598 CC',
        'carburant': 'ESSENCE',
        'alimentation': 'INJECTION DIRECTE',
        'boite_vitesse': 'BVA',
        'transmission': 'MECANIQUE / AVANT',
      };

      for (final field in kPvSpecFields) {
        final ctrl = _specControllers[field.key];
        if (ctrl != null) {
          ctrl.text = dummySpecs[field.key] ?? (field.example.isNotEmpty ? field.example : '//');
        }
      }

      // Auto-assign any available inspection photos to empty slots
      final available = _photoPool.availablePhotos;
      if (available.isNotEmpty) {
        var photoIdx = 0;
        for (final slot in _photoPool.slots.values) {
          if (slot.selectedPhotoUrl == null || slot.selectedPhotoUrl!.isEmpty) {
            slot.selectedPhotoUrl = available[photoIdx % available.length].url;
            photoIdx++;
          }
        }
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Formulaire pré-rempli avec les données de test !'),
        backgroundColor: AppColors.secondary,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showPhotoSlotSelector(String slotKey) {
    final slot = _photoPool.slots[slotKey]!;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.base),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Sélectionner pour : ${slot.label}', style: AppTypography.heading18),
                    IconButton(
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Touchez une photo parmi celles inspectées pour l\'affecter à cet emplacement :',
                    style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: AppSpacing.base),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1,
                    ),
                    itemCount: _photoPool.availablePhotos.length,
                    itemBuilder: (ctx, i) {
                      final item = _photoPool.availablePhotos[i];
                      final isCurrent = slot.selectedPhotoUrl == item.url;

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            slot.selectedPhotoUrl = item.url;
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isCurrent ? AppColors.primary : AppColors.border,
                              width: isCurrent ? 3 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                item.url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Center(
                                  child: Icon(LucideIcons.imageOff, color: AppColors.textMuted),
                                ),
                              ),
                              Positioned(
                                bottom: 0,
                                left: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                                  color: Colors.black54,
                                  child: Text(
                                    item.label,
                                    style: const TextStyle(color: Colors.white, fontSize: 10),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (slot.selectedPhotoUrl != null)
                  PSButton(
                    label: 'Vider cet emplacement',
                    variant: PSButtonVariant.destructive,
                    icon: LucideIcons.trash2,
                    onPressed: () {
                      setState(() {
                        slot.selectedPhotoUrl = null;
                      });
                      Navigator.of(ctx).pop();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submitGeneratePv() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veuillez remplir tous les champs obligatoires (marqués par *).'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final pvNum = _pvNumberCtrl.text.trim();
    final owner = _ownerCtrl.text.trim();
    final vin = _vinCtrl.text.trim();
    final couleur = _couleurCtrl.text.trim();

    if (pvNum.isEmpty || owner.isEmpty || vin.isEmpty || couleur.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Numéro de PV, propriétaire, VIN et couleur sont obligatoires.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    // Check for missing photo slots
    final emptySlots = _photoPool.slots.entries
        .where((e) => e.value.selectedPhotoUrl == null || e.value.selectedPhotoUrl!.isEmpty)
        .map((e) => e.value.label)
        .toList();

    if (emptySlots.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(LucideIcons.alertTriangle, color: AppColors.warning),
              SizedBox(width: 8),
              Text('Photo(s) manquante(s)'),
            ],
          ),
          content: Text(
            '${emptySlots.length} emplacement(s) photo n\'ont pas de photo sélectionnée :\n'
            '• ${emptySlots.join('\n• ')}\n\n'
            'La case apparaîtra vierge sur la page 2 du PV. Souhaitez-vous continuer ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Générer quand même', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );

      if (proceed != true) return;
    }

    setState(() => _isGenerating = true);

    try {
      final session = ref.read(sessionProvider);
      if (session == null || session.memberId.isEmpty) {
        throw AppException('Session expirée. Veuillez vous reconnecter.');
      }

      // 1. Prepare fields map
      final fields = <String, dynamic>{
        'pv_number': pvNum.toUpperCase(),
        'pv_date': _formatDate(_dateExpertise),
        'lieu_expertise': _lieuExpertiseCtrl.text.trim().toUpperCase(),
        'ville_signature': _villeSignatureCtrl.text.trim().toUpperCase(),
        'owner_name': owner.toUpperCase(),
        'vin': vin.toUpperCase(),
        'couleur': couleur.toUpperCase(),
        'etat_vehicule': _etatVehicule,
        'kilometrage': _kmCtrl.text.trim().isNotEmpty ? int.tryParse(_kmCtrl.text.trim()) : null,
        'documents_presentes': _documentsPresentesCtrl.text.trim().toUpperCase(),
        'sigle_constructeur': _sigleConstructeurCtrl.text.trim().toUpperCase(),
        'a_subi_transformation': _aSubiTransformation,
        'conforme': _conforme,
        'commentaires': _commentairesCtrl.text.trim(),
      };

      // Add 25 spec fields
      for (final entry in _specControllers.entries) {
        final val = normBlank(entry.value.text);
        fields[entry.key] = val;
      }

      // 2. Call microservice
      final client = ref.read(pvServiceClientProvider);
      final result = await client.generatePv(
        memberId: session.memberId,
        sourceType: widget.sourceType,
        sourceId: widget.sourceId,
        modelSpecId: _selectedFiche?.id,
        fields: fields,
        photos: _photoPool.toPhotosPayload(),
      );

      // 3. Persist side effects to database
      final supabase = Supabase.instance.client;
      // Persist owner_name to vehicles if changed
      try {
        await supabase
            .from('vehicles')
            .update({'owner_name': owner.toUpperCase()})
            .eq('company_id', session.companyId)
            .eq('vin', vin);
      } catch (_) {}

      // Persist color to inspections or reserve_inspections
      try {
        final table = widget.sourceType == 'inspection' ? 'inspections' : 'reserve_inspections';
        await supabase
            .from(table)
            .update({'color': couleur.toUpperCase()})
            .eq('id', widget.sourceId);
      } catch (_) {}

      // If user checked "Mémoriser / Créer une fiche modèle"
      if (_saveAsNewFiche) {
        try {
          final specRepo = ref.read(vehicleModelSpecRepositoryProvider);
          if (specRepo != null) {
            final specsMap = <String, String>{};
            for (final entry in _specControllers.entries) {
              final v = normBlank(entry.value.text);
              if (v.isNotEmpty) specsMap[entry.key] = v;
            }
            final customName = _specControllers['type_commercial']?.text.trim() ?? '';
            final ficheName = customName.isNotEmpty ? customName : widget.vehicle.model;

            await specRepo.create(
              name: ficheName,
              specs: specsMap,
              aliases: [widget.vehicle.model],
            );
          }
        } catch (_) {}
      }

      // 4. Invalidate PV reports stream so the list updates immediately
      ref.invalidate(pvReportsStreamProvider);

      // 5. Show success bottom sheet
      if (mounted) {
        _showSuccessSheet(result, pvNum, vin);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur génération : ${e.toString()}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  void _showSuccessSheet(PvGenerateResult result, String pvNum, String vin) {
    showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.successBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(LucideIcons.checkCheck, size: 36, color: AppColors.success),
                ),
                const SizedBox(height: AppSpacing.base),
                Text('Procès-Verbal généré !', style: AppTypography.heading24),
                const SizedBox(height: 4),
                Text('N° $pvNum • VIN $vin',
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      color: AppColors.textSecondary,
                    )),
                const SizedBox(height: AppSpacing.base),
                Text(
                  'Le document officiel 2 pages conforme aux Mines a été généré et archivé.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  children: [
                    Expanded(
                      child: PSButton(
                        label: 'Télécharger',
                        icon: LucideIcons.download,
                        onPressed: () async {
                          await FileDownloadHelper.downloadPdf(
                            bytes: result.bytes,
                            filename: result.filename,
                          );
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text('Téléchargement lancé avec succès !'),
                                backgroundColor: AppColors.success,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: PSButton(
                        label: 'Partager',
                        icon: LucideIcons.share2,
                        variant: PSButtonVariant.secondary,
                        onPressed: () async {
                          await FileDownloadHelper.sharePdf(
                            bytes: result.bytes,
                            filename: result.filename,
                            subject: 'Procès-Verbal d\'Expertise $pvNum',
                            text: 'Procès-Verbal d\'Expertise $pvNum (VIN: $vin)',
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: PSButton(
                        label: 'Terminer',
                        variant: PSButtonVariant.ghost,
                        onPressed: () {
                          Navigator.of(ctx).pop(); // dismiss sheet
                          Navigator.of(context).pop(true); // pop generate screen
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final isBoss = session?.role == 'boss';

    if (!isBoss) {
      return const Scaffold(
        appBar: PSAppBar(title: 'Générer le PV'),
        body: Center(
          child: PSEmptyState(
            icon: LucideIcons.shieldAlert,
            title: 'Accès réservé',
            subtitle: 'Seul le patron a accès à la génération des PV d\'expertise.',
          ),
        ),
      );
    }

    final isWide = MediaQuery.of(context).size.width >= 720;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: widget.existingPv != null ? 'Régénérer le PV' : 'Générer le PV d\'Expertise',
        actions: [
          TextButton.icon(
            icon: const Icon(LucideIcons.flaskConical, size: 16, color: AppColors.secondary),
            label: Text(
              'Remplir (Test)',
              style: AppTypography.label.copyWith(color: AppColors.secondary, fontSize: 13),
            ),
            onPressed: _fillWithTestData,
          ),
          if (_photoPool.availablePhotos.isNotEmpty)
            TextButton.icon(
              icon: _isReadingAiPhotos
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                    )
                  : const Icon(LucideIcons.sparkles, size: 16, color: AppColors.primary),
              label: Text(
                'Lire photos (IA)',
                style: AppTypography.label.copyWith(color: AppColors.primary, fontSize: 13),
              ),
              onPressed: _isReadingAiPhotos ? null : _runAiPhotoAnalysis,
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ResponsiveContent(
          maxWidth: 1000,
          padding: const EdgeInsets.all(AppSpacing.base),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Quick Test Auto-Fill Card
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryLight,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                    border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.flaskConical, color: AppColors.secondary, size: 20),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'Mode Test : Remplir automatiquement tous les champs (25 specs + dossier + photos) en 1 clic.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      PSButton(
                        label: 'Remplir (Test)',
                        variant: PSButtonVariant.secondary,
                        isSmall: true,
                        icon: LucideIcons.flaskConical,
                        onPressed: _fillWithTestData,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.base),

                // Duplicate VIN Banner if detected
                if (_existingVinPv != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.warningBg,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                      border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(LucideIcons.info, color: AppColors.warning, size: 20),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Un PV existe déjà pour ce VIN (n° ${_existingVinPv!.pvNumber} du ${_formatDate(_existingVinPv!.createdAt)}). '
                            'Générer créera une nouvelle version de ce document.',
                            style: AppTypography.bodySmall.copyWith(color: const Color(0xFF92400E)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.base),
                ],

                // Suggested Fiche Modèle Banner
                if (_suggestedFiche != null && _selectedFiche == null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.primarySubtle,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(LucideIcons.sparkles, color: AppColors.primary, size: 20),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            'Fiche modèle suggérée : ${_suggestedFiche!.name}',
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        PSButton(
                          label: 'Appliquer',
                          variant: PSButtonVariant.secondary,
                          isSmall: true,
                          onPressed: () {
                            setState(() {
                              _selectedFiche = _suggestedFiche;
                              _applyFicheSpecs(_suggestedFiche!);
                              _suggestedFiche = null;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.base),
                ],

                if (isWide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            _buildDossierCard(),
                            const SizedBox(height: AppSpacing.base),
                            _buildVehicleCard(),
                            const SizedBox(height: AppSpacing.base),
                            _buildConclusionsCard(),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.base),
                      Expanded(
                        child: Column(
                          children: [
                            _buildFicheModelCard(),
                            const SizedBox(height: AppSpacing.base),
                            _buildPhotosCard(),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  _buildDossierCard(),
                  const SizedBox(height: AppSpacing.base),
                  _buildVehicleCard(),
                  const SizedBox(height: AppSpacing.base),
                  _buildFicheModelCard(),
                  const SizedBox(height: AppSpacing.base),
                  _buildConclusionsCard(),
                  const SizedBox(height: AppSpacing.base),
                  _buildPhotosCard(),
                ],

                const SizedBox(height: AppSpacing.xl),
                PSButton(
                  label: _isGenerating ? 'Génération en cours...' : 'Générer le PV d\'Expertise',
                  icon: LucideIcons.fileCheck,
                  isLoading: _isGenerating,
                  onPressed: _isGenerating ? null : _submitGeneratePv,
                ),
                const SizedBox(height: AppSpacing.xxl),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDossierCard() {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.fileText, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('DOSSIER & EXPERTISE', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          PSInput(
            controller: _pvNumberCtrl,
            label: 'Numéro de Procès-Verbal *',
            hint: 'Ex: PV-2024-00123',
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _selectDate(context, true),
                  child: AbsorbPointer(
                    child: PSInput(
                      controller: TextEditingController(text: _formatDate(_dateExpertise)),
                      label: 'Date expertise *',
                      suffixIcon: const Icon(LucideIcons.calendar, size: 16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: GestureDetector(
                  onTap: () => _selectDate(context, false),
                  child: AbsorbPointer(
                    child: PSInput(
                      controller: TextEditingController(text: _formatDate(_dateSignature)),
                      label: 'Date signature *',
                      suffixIcon: const Icon(LucideIcons.calendar, size: 16),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: PSInput(
                  controller: _lieuExpertiseCtrl,
                  label: 'Lieu d\'expertise *',
                  hint: 'Ex: JIJEL',
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: PSInput(
                  controller: _villeSignatureCtrl,
                  label: 'Fait à (Ville) *',
                  hint: 'Ex: MEDEA',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleCard() {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.car, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('VÉHICULE & PROPRIÉTAIRE', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          PSInput(
            controller: _ownerCtrl,
            label: 'Propriétaire / Destinataire *',
            hint: 'Ex: SARL AUTO IMPORT ALGERIE',
          ),
          const SizedBox(height: AppSpacing.sm),
          PSInput(
            controller: _vinCtrl,
            label: 'Numéro de Châssis (VIN 17 car.) *',
            isVin: true,
            hint: '17 caractères sans I, O, Q',
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: PSInput(
                  controller: _couleurCtrl,
                  label: 'Couleur *',
                  hint: 'Ex: BLANCHE, NOIRE',
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: PSInput(
                  controller: _kmCtrl,
                  label: 'Kilométrage compteur',
                  hint: 'Ex: 14250',
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text('État du véhicule :', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Occasion'),
                  value: 'Occasion',
                  groupValue: _etatVehicule,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (val) {
                    if (val != null) setState(() => _etatVehicule = val);
                  },
                ),
              ),
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Neuf'),
                  value: 'Neuf',
                  groupValue: _etatVehicule,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (val) {
                    if (val != null) setState(() => _etatVehicule = val);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConclusionsCard() {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.checkSquare, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('CONCLUSIONS & MENTIONS', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          PSInput(
            controller: _documentsPresentesCtrl,
            label: 'Documents présentés *',
            hint: 'Ex: BL-FACTURE-CARTE GRISE',
          ),
          const SizedBox(height: AppSpacing.sm),
          PSInput(
            controller: _sigleConstructeurCtrl,
            label: 'Sigle du constructeur *',
            hint: 'Ex: ABSENCE DU SIGLE DU CONSTRUCTEUR',
          ),
          const SizedBox(height: AppSpacing.base),
          SwitchListTile(
            title: const Text('A subi des transformations notables'),
            subtitle: Text(
              _aSubiTransformation ? 'Mention "A subi" conservée' : 'Mention "N\'a pas subi" conservée',
              style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
            ),
            value: _aSubiTransformation,
            activeThumbColor: AppColors.primary,
            contentPadding: EdgeInsets.zero,
            onChanged: (val) => setState(() => _aSubiTransformation = val),
          ),
          SwitchListTile(
            title: const Text('Conforme aux dispositions réglementaires'),
            subtitle: Text(
              _conforme ? 'Mention "Est conforme" conservée' : 'Mention "Non conforme" conservée',
              style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
            ),
            value: _conforme,
            activeThumbColor: AppColors.primary,
            contentPadding: EdgeInsets.zero,
            onChanged: (val) => setState(() => _conforme = val),
          ),
          const SizedBox(height: AppSpacing.sm),
          PSInput(
            controller: _commentairesCtrl,
            label: 'Commentaires officiels',
            maxLines: 3,
          ),
        ],
      ),
    );
  }

  Widget _buildFicheModelCard() {
    final specRepo = ref.watch(vehicleModelSpecRepositoryProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.clipboardList, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('CARACTÉRISTIQUES TECHNIQUES', style: AppTypography.sectionHeader),
              ),
              if (_selectedFiche != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.successBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Fiche liée',
                    style: AppTypography.body12.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.base),

          // Dropdown for Fiche Modèle
          FutureBuilder<List<VehicleModelSpec>>(
            future: specRepo?.list() ?? Future.value([]),
            builder: (ctx, snapshot) {
              final list = snapshot.data ?? [];
              return DropdownButtonFormField<String>(
                isExpanded: true,
                value: _selectedFiche?.id,
                decoration: InputDecoration(
                  labelText: 'Fiche Modèle',
                  hintText: 'Sélectionner une fiche pré-remplie',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusInput)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('Saisie libre (sans fiche)'),
                  ),
                  ...list.map((f) => DropdownMenuItem(
                        value: f.id,
                        child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (val) {
                  setState(() {
                    if (val == null) {
                      _selectedFiche = null;
                    } else {
                      final chosen = list.firstWhere((f) => f.id == val);
                      _selectedFiche = chosen;
                      _applyFicheSpecs(chosen);
                    }
                  });
                },
              );
            },
          ),

          const SizedBox(height: AppSpacing.base),
          Text(
            'Les 25 caractéristiques officielles de l\'Annexe VII. Les champs laissés vides porteront la mention "//".',
            style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.base),

          // Accordion for the 4 spec sections
          for (final section in PvSection.values)
            _buildSpecSectionAccordion(section),

          const SizedBox(height: AppSpacing.sm),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _saveAsNewFiche,
            onChanged: (val) => setState(() => _saveAsNewFiche = val ?? false),
            title: Text(
              'Enregistrer ou mettre à jour la Fiche Modèle pour ce véhicule',
              style: AppTypography.bodySmall.copyWith(fontWeight: FontWeight.w600),
            ),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ],
      ),
    );
  }

  Widget _buildSpecSectionAccordion(PvSection section) {
    final fields = kPvSpecFields.where((f) => f.section == section).toList();

    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        title: Text(
          section.label,
          style: AppTypography.bodyMedium.copyWith(fontWeight: FontWeight.bold),
        ),
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: AppSpacing.md),
        children: fields.map((f) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: PSInput(
              controller: _specControllers[f.key],
              label: f.label,
              hint: f.example.isNotEmpty ? 'Ex: ${f.example}' : null,
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildPhotosCard() {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.camera, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('PHOTOS DU PV (PAGE 2 — 2x2)', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '4 emplacements obligatoires pour le procès-verbal. Touchez une photo pour changer ou pivoter.',
            style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.base),

          GridView.count(
            crossAxisCount: 2,
            crossAxisSpacing: AppSpacing.md,
            mainAxisSpacing: AppSpacing.md,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 0.85,
            children: _photoPool.slots.entries.map((entry) {
              return _buildPhotoSlotItem(entry.key, entry.value);
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoSlotItem(String slotKey, PvPhotoSlotState slot) {
    final hasPhoto = slot.selectedPhotoUrl != null && slot.selectedPhotoUrl!.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasPhoto ? AppColors.border : AppColors.warning.withValues(alpha: 0.6),
          width: hasPhoto ? 1 : 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    slot.label,
                    style: AppTypography.body12.copyWith(fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (hasPhoto)
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        slot.rotateClockwise();
                      });
                    },
                    child: Tooltip(
                      message: 'Faire pivoter 90°',
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.primarySubtle,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Icon(LucideIcons.rotateCw, size: 14, color: AppColors.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Image preview area
          Expanded(
            child: GestureDetector(
              onTap: () => _showPhotoSlotSelector(slotKey),
              child: hasPhoto
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        RotatedBox(
                          quarterTurns: slot.rotation ~/ 90,
                          child: Image.network(
                            slot.selectedPhotoUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Icon(LucideIcons.imageOff, color: AppColors.textMuted),
                            ),
                          ),
                        ),
                        if (slot.rotation > 0)
                          Positioned(
                            top: 4,
                            right: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xB3000000),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${slot.rotation}°',
                                style: const TextStyle(color: Colors.white, fontSize: 10),
                              ),
                            ),
                          ),
                      ],
                    )
                  : Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.imagePlus, color: AppColors.textMuted, size: 28),
                          const SizedBox(height: 4),
                          Text(
                            'Choisir photo',
                            style: AppTypography.body12.copyWith(color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
