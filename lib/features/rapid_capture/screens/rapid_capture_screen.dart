import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/camera/capture_session_config.dart';
import '../../../core/camera/persistent_capture_view.dart';
import '../../../core/services/session_service.dart';
import '../../../data/repositories/reserve_repository.dart';
import '../../../core/widgets/sync_status_pill.dart';

/// Persistent, full-screen camera interface for rapid bulk pre-capture.
/// Photos are compressed and queued locally; the UploadQueueWorker syncs
/// them to Supabase in the background without blocking the user.
class RapidCaptureScreen extends ConsumerStatefulWidget {
  final String? vesselId;
  final String? vesselName;

  const RapidCaptureScreen({super.key, this.vesselId, this.vesselName});

  @override
  ConsumerState<RapidCaptureScreen> createState() => _RapidCaptureScreenState();
}

class _RapidCaptureScreenState extends ConsumerState<RapidCaptureScreen> {
  int _vehiclesCaptured = 0;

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

  Future<void> _saveVehicleAndAdvance(
    List<String> photoPaths,
    String? detectedVin,
    bool vinConfirmed,
  ) async {
    if (photoPaths.isEmpty) return;

    final session = ref.read(sessionProvider);
    if (session == null) return;

    final repo = ref.read(reserveRepositoryProvider);
    if (repo == null) return;

    try {
      await repo.addRapidCaptureItem(
        vin: detectedVin,
        vinConfirmed: vinConfirmed,
        localPhotoPaths: List.from(photoPaths),
        employeeId: session.memberId,
        employeeName: session.memberName,
        vesselId: widget.vesselId,
      );

      setState(() => _vehiclesCaptured++);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Erreur enregistrement: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<bool> _onWillPop() async {
    // The shared view manages its own photo state; rapid capture always
    // allows exit since each vehicle is saved individually via "Suivant".
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            PersistentCaptureView(
              config: CaptureSessionConfig(
                slotLabels: null,
                minPhotos: 1,
                allowExtraPhotos: true,
                runVinOcrOnFirstPhoto: true,
                primaryActionLabel: 'Suivant',
                onComplete: _saveVehicleAndAdvance,
              ),
            ),

            // Top-left back button & vehicle counter (screen-level, not in shared view)
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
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
                    const SyncStatusPill(),
                    const SizedBox(width: 8),
                    // Vessel name pill
                    if (widget.vesselName != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.ship,
                                color: Colors.white, size: 13),
                            const SizedBox(width: 5),
                            ConstrainedBox(
                              constraints:
                                  const BoxConstraints(maxWidth: 100),
                              child: Text(
                                widget.vesselName!,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (widget.vesselName != null)
                      const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.car,
                              color: Colors.white70, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            '$_vehiclesCaptured enregistrés',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 48), // room for flash toggle in shared view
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
