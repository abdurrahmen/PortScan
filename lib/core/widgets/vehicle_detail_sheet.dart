import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import '../responsive/responsive_layout.dart';
import '../../data/models.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/inspection_repository.dart';
import 'vehicle_form_sheet.dart';
import '../utils/photo_filename_utils.dart';
import '../services/session_service.dart';
import '../../features/pv/screens/generate_pv_screen.dart';

class VehicleDetailSheet extends ConsumerWidget {
  final Vehicle vehicle;
  /// Photos from a reserve item — passed when opening from Ma Réserve / La Réserve
  /// so the sheet doesn't have to look them up from the `inspections` table.
  final List<String> reservePhotoUrls;

  const VehicleDetailSheet({
    super.key,
    required this.vehicle,
    this.reservePhotoUrls = const [],
  });

  static void show(
    BuildContext context, {
    required Vehicle vehicle,
    List<String> reservePhotoUrls = const [],
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.85,
        expand: false,
        builder: (context, scrollController) => VehicleDetailSheet(
          vehicle: vehicle,
          reservePhotoUrls: reservePhotoUrls,
        ),
      ),
    );
  }

  static void _openEdit(BuildContext context, Vehicle vehicle) {
    VehicleFormSheet.show(context, existingVehicle: vehicle);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final isBoss = session?.role == 'boss';
    final vessels = ref.watch(vesselsStreamProvider).valueOrNull ?? [];
    final categories = ref.watch(categoriesProvider).valueOrNull ?? [];
    final inspections = ref.watch(inspectionsStreamProvider).valueOrNull ?? [];

    final vessel = vessels.where((v) => v.id == vehicle.vesselId).isEmpty
        ? Vessel(id: '', name: 'Inconnu')
        : vessels.firstWhere((v) => v.id == vehicle.vesselId);

    VehicleCategory? category;
    if (vehicle.categoryId != null) {
      category = categories.where((c) => c.id == vehicle.categoryId).isEmpty
          ? null
          : categories.firstWhere((c) => c.id == vehicle.categoryId);
    }

    final matchingInspections = inspections.where((ins) => ins.vin == vehicle.vin).toList();
    final inspection = matchingInspections.isEmpty
        ? Inspection(
            id: '',
            vin: vehicle.vin,
            model: vehicle.model,
            type: vehicle.type,
            vesselName: vessel.name,
            memberName: vehicle.foundByName ?? 'Non spécifié',
            timestamp: vehicle.foundTime ?? '--:--',
            notes: null,
          )
        : matchingInspections.first;

    // Use reserve photos when provided (reserve items store photos in reserve_inspections,
    // not in inspections — so inspectionsStreamProvider won't find them).
    final displayPhotoUrls = reservePhotoUrls.isNotEmpty
        ? reservePhotoUrls
        : inspection.photoUrls;

    final isOld = vehicle.type == VehicleType.ancienne;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: Stack(
        children: [
          // Drag handle
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              margin: const EdgeInsets.only(top: 8),
              width: 32,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          // Content
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 12),
                        // 17-char Selectable VIN
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                vehicle.vin,
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.copy, size: 16, color: AppColors.textMuted),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: vehicle.vin));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('VIN copié dans le presse-papiers'),
                                    duration: Duration(seconds: 2),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Badges Row (Status & Urgent)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildStatusBadge(vehicle.status),
                            if (vehicle.urgent)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppColors.errorBg,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.alertTriangle, size: 14, color: AppColors.error),
                                    SizedBox(width: 4),
                                    Text(
                                      'Urgent',
                                      style: TextStyle(
                                        color: AppColors.error,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        // Info Rows
                        _buildInfoRow('Modèle', vehicle.model),
                        if (vehicle.ownerName != null && vehicle.ownerName!.isNotEmpty)
                          _buildInfoRow('Propriétaire', vehicle.ownerName!),
                        _buildInfoRow('Navire', vessel.name),
                        if (vehicle.transiteur != null && vehicle.transiteur!.isNotEmpty)
                          _buildInfoRow('Transitaire', vehicle.transiteur!),
                        if (category != null)
                          _buildInfoRowWithWidget(
                            'Catégorie',
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.getCategoryBg(category.colorIndex).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                category.name,
                                style: TextStyle(
                                  color: AppColors.getCategoryText(category.colorIndex),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        _buildInfoRow(
                          'Trouvé par',
                          inspection.memberName,
                          suffixIcon: inspection.memberName != 'Non spécifié'
                              ? CircleAvatar(
                                  radius: 10,
                                  backgroundColor: AppColors.getCategoryBg(0),
                                  child: Text(
                                    inspection.memberName.substring(0, 1).toUpperCase(),
                                    style: TextStyle(
                                      color: AppColors.getCategoryText(0),
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        _buildInfoRow('Date / heure', inspection.timestamp),
                        if (isOld && inspection.km != null)
                          _buildInfoRow('Kilométrage', '${inspection.km} km'),
                        const SizedBox(height: 24),
                        // Photos Section
                        Text('Photos', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: 8),
                        _buildPhotosSection(context, displayPhotoUrls),
                        const SizedBox(height: 24),
                        // Notes Section
                        if (inspection.notes != null && inspection.notes!.isNotEmpty) ...[
                          Text('Observations / Notes', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(
                              inspection.notes!,
                              style: AppTypography.body14.copyWith(
                                color: AppColors.textPrimary,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Action buttons row
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        child: Text(
                          'Fermer',
                          style: AppTypography.label.copyWith(color: AppColors.textPrimary),
                        ),
                      ),
                    ),
                    if (displayPhotoUrls.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              showDialog(
                                context: context,
                                barrierDismissible: false,
                                builder: (_) => const Center(child: CircularProgressIndicator()),
                              );
                              await PhotoDownloadUtils.downloadAndShareZip(
                                vin: vehicle.vin,
                                type: vehicle.type.name,
                                categoryName: category?.name,
                                photoUrls: displayPhotoUrls,
                              );
                              if (context.mounted) Navigator.of(context).pop(); // pop progress indicator
                            } catch (e) {
                              if (context.mounted) {
                                Navigator.of(context).pop(); // pop progress indicator
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Erreur: ${e.toString()}'),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                              }
                            }
                          },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          icon: const Icon(LucideIcons.download, size: 16, color: AppColors.textPrimary),
                          label: Text(
                            'Télécharger',
                            style: AppTypography.label.copyWith(color: AppColors.textPrimary, fontSize: 13),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          _openEdit(context, vehicle);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(LucideIcons.pencil, size: 16),
                        label: Text(
                          'Modifier',
                          style: AppTypography.label.copyWith(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
                if (isBoss) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final String sourceType = reservePhotoUrls.isNotEmpty ? 'reserve' : 'inspection';
                        final String sourceId = matchingInspections.isNotEmpty
                            ? matchingInspections.first.id
                            : (reservePhotoUrls.isNotEmpty ? vehicle.id : '');

                        if (sourceId.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Aucune inspection trouvée pour ce véhicule. Inspectez-le d\'abord.'),
                              backgroundColor: AppColors.warning,
                            ),
                          );
                          return;
                        }

                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => GeneratePvScreen(
                              vehicle: vehicle,
                              sourceType: sourceType,
                              sourceId: sourceId,
                              photoUrls: displayPhotoUrls,
                              initialKm: matchingInspections.isNotEmpty ? matchingInspections.first.km : null,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1E3A8A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(LucideIcons.fileCheck, size: 18),
                      label: const Text(
                        'Générer le PV d\'Expertise',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(VehicleStatus status) {
    String label = '';
    Color color = Colors.grey;
    IconData icon = LucideIcons.helpCircle;

    switch (status) {
      case VehicleStatus.enAttente:
        label = 'En attente';
        color = AppColors.warning;
        icon = LucideIcons.clock;
        break;
      case VehicleStatus.trouve:
        label = 'Trouvé';
        color = AppColors.primary;
        icon = LucideIcons.eye;
        break;
      case VehicleStatus.fait:
        label = 'Fait';
        color = AppColors.success;
        icon = LucideIcons.checkCircle;
        break;
      case VehicleStatus.capture:
        label = 'Capturé';
        color = AppColors.success;
        icon = LucideIcons.camera;
        break;
      case VehicleStatus.horsListe:
        label = 'Hors liste';
        color = AppColors.textSecondary;
        icon = LucideIcons.slash;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value, {Widget? suffixIcon}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(label, style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
          const Spacer(),
          if (suffixIcon != null) ...[
            suffixIcon,
            const SizedBox(width: 6),
          ],
          Text(value, style: AppTypography.body14.copyWith(color: AppColors.textPrimary)),
        ],
      ),
    );
  }

  Widget _buildInfoRowWithWidget(String label, Widget valueWidget) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Text(label, style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
          const Spacer(),
          valueWidget,
        ],
      ),
    );
  }

  /// Decodes a "data:image/jpeg;base64,..." URI to raw bytes.
  static Uint8List _decodeBase64Photo(String dataUri) {
    final comma = dataUri.indexOf(',');
    final b64 = comma >= 0 ? dataUri.substring(comma + 1) : dataUri;
    return base64Decode(b64);
  }

  static Widget _photoErrorBox() => Container(
        width: 80,
        height: 80,
        color: AppColors.border,
        child: const Icon(LucideIcons.image, color: AppColors.textMuted),
      );

  Widget _buildPhotosSection(BuildContext context, List<String> photoUrls) {
    if (photoUrls.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            const Icon(LucideIcons.cameraOff, size: 32, color: AppColors.textMuted),
            const SizedBox(height: 8),
            Text(
              'Aucune photo — inspection non effectuée',
              style: AppTypography.body12.copyWith(color: AppColors.textMuted),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photoUrls.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final url = photoUrls[index];
          final isBase64 = url.startsWith('data:image');
          return GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => _FullScreenPhotoViewer(
                      photoUrls: photoUrls, initialIndex: index),
                ),
              );
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: isBase64
                  ? Image.memory(
                      _decodeBase64Photo(url),
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _photoErrorBox(),
                    )
                  : Image.network(
                      url,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _photoErrorBox(),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _FullScreenPhotoViewer extends StatelessWidget {
  final List<String> photoUrls;
  final int initialIndex;

  const _FullScreenPhotoViewer({required this.photoUrls, required this.initialIndex});

  @override
  Widget build(BuildContext context) {
    final pageController = PageController(initialPage: initialIndex);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: PhotoViewGallery.builder(
        scrollPhysics: const BouncingScrollPhysics(),
        builder: (BuildContext context, int index) {
          final url = photoUrls[index];
          final isBase64 = url.startsWith('data:image');
          ImageProvider imageProvider;
          if (isBase64) {
            final comma = url.indexOf(',');
            final b64 = comma >= 0 ? url.substring(comma + 1) : url;
            imageProvider = MemoryImage(base64Decode(b64));
          } else {
            imageProvider = NetworkImage(url);
          }
          return PhotoViewGalleryPageOptions(
            imageProvider: imageProvider,
            initialScale: PhotoViewComputedScale.contained,
            heroAttributes: PhotoViewHeroAttributes(tag: url),
          );
        },
        itemCount: photoUrls.length,
        loadingBuilder: (context, event) => const Center(
          child: CircularProgressIndicator(),
        ),
        pageController: pageController,
      ),
    );
  }
}
