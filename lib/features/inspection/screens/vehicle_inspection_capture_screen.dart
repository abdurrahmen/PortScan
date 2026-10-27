import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/camera/capture_session_config.dart';
import '../../../core/camera/persistent_capture_view.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models.dart';
import '../../../data/repositories/inspection_repository.dart';
import '../../../data/repositories/vehicle_repository.dart';
import '../../../core/database/local_database.dart';
import 'package:drift/drift.dart' show Value;

/// Camera-first inspection screen for a specific vehicle.
///
/// Opens the camera immediately. When the user presses "Terminer",
/// photos are read from disk, submitted as an inspection, and the
/// vehicle status is updated to "fait".
class VehicleInspectionCaptureScreen extends ConsumerStatefulWidget {
  final Vehicle vehicle;

  const VehicleInspectionCaptureScreen({super.key, required this.vehicle});

  @override
  ConsumerState<VehicleInspectionCaptureScreen> createState() =>
      _VehicleInspectionCaptureScreenState();
}

class _VehicleInspectionCaptureScreenState
    extends ConsumerState<VehicleInspectionCaptureScreen> {
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _onComplete(
    List<String> photoPaths,
    String? detectedVin,
    bool vinConfirmed,
  ) async {
    if (photoPaths.isEmpty || _isSubmitting) return;

    final session = ref.read(sessionProvider);
    if (session == null) return;

    final inspectionRepo = ref.read(inspectionRepositoryProvider);
    final vehicleRepo = ref.read(vehicleRepositoryProvider);
    if (inspectionRepo == null) return;

    setState(() => _isSubmitting = true);

    try {
      // Read photo files into memory
      final Map<String, List<int>> photoData = {};
      for (int i = 0; i < photoPaths.length; i++) {
        final file = File(photoPaths[i]);
        if (await file.exists()) {
          photoData['photo_$i'] = await file.readAsBytes();
        }
      }

      if (photoData.isEmpty) {
        _showError('Aucune photo valide trouvée');
        return;
      }

      // Submit the inspection
      try {
        await inspectionRepo.addInspection(
          vin: widget.vehicle.vin.isNotEmpty ? widget.vehicle.vin : null,
          vesselId: widget.vehicle.vesselId.isNotEmpty
              ? widget.vehicle.vesselId
              : null,
          type: widget.vehicle.type,
          model: widget.vehicle.model,
          km: null,
          notes: null,
          photoData: photoData,
          memberId: session.memberId,
        );
      } catch (e) {
        final errStr = e.toString().toLowerCase();
        final isNetwork = errStr.contains('réseau') ||
            errStr.contains('connexion') ||
            errStr.contains('socket') ||
            errStr.contains('timeout') ||
            errStr.contains('stockage') ||
            errStr.contains('storage') ||
            errStr.contains('failed host lookup');
        if (isNetwork) {
          final localDb = ref.read(localDatabaseProvider);
          final localId = DateTime.now().millisecondsSinceEpoch.toString();
          for (int i = 0; i < photoPaths.length; i++) {
            await localDb.into(localDb.pendingPhotoUploads).insert(
              PendingPhotoUploadsCompanion.insert(
                id: '${localId}_$i',
                reserveEntryId: localId,
                localFilePath: photoPaths[i],
                photoIndex: i,
                status: const Value('pending'),
                createdAt: Value(DateTime.now()),
              ),
            );
          }
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Enregistré hors-ligne · en attente de synchronisation ⏳'),
                backgroundColor: AppColors.primary,
              ),
            );
            Navigator.of(context).pop();
            return;
          }
        }
        rethrow;
      }

      // Mark vehicle as done
      if (vehicleRepo != null && widget.vehicle.vin.isNotEmpty) {
        try {
          await vehicleRepo.updateVehicleStatus(
            widget.vehicle.vin,
            VehicleStatus.fait,
          );
        } catch (_) {
          // Non-critical — inspection already saved
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Inspection enregistrée ✓'),
            backgroundColor: AppColors.success,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      _showError('Erreur: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );
    }
  }

  Future<bool> _onWillPop() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: const Text('Quitter l\'inspection ?',
            style: TextStyle(color: Colors.white)),
        content: const Text(
          'Les photos prises ne seront pas enregistrées.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Rester'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Quitter'),
          ),
        ],
      ),
    );
    return confirm ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final displayVin = widget.vehicle.vin.length > 6
        ? '...${widget.vehicle.vin.substring(widget.vehicle.vin.length - 6)}'
        : widget.vehicle.vin;

    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Camera view
            if (_isSubmitting)
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 16),
                    Text('Enregistrement en cours...',
                        style: TextStyle(color: Colors.white70, fontSize: 14)),
                  ],
                ),
              )
            else
              PersistentCaptureView(
                config: CaptureSessionConfig(
                  slotLabels: null,
                  minPhotos: 1,
                  allowExtraPhotos: true,
                  runVinOcrOnFirstPhoto: false,
                  primaryActionLabel: 'Terminer',
                  onComplete: _onComplete,
                ),
              ),

            // Top overlay: back button + vehicle info
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    // Back / close button
                    GestureDetector(
                      onTap: () async {
                        if (await _onWillPop()) Navigator.of(context).pop();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black38,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(LucideIcons.x,
                            color: Colors.white, size: 20),
                      ),
                    ),
                    const Spacer(),

                    // Vehicle info pill
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.clipboardCheck,
                              color: Colors.white, size: 13),
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 180),
                            child: Text(
                              '${widget.vehicle.model} · $displayVin',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 48), // room for flash toggle
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
