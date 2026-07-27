import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../core/camera/capture_session_config.dart';
import '../../../core/camera/persistent_capture_view.dart';

/// Full-screen 4-slot structured inspection camera.
///
/// Given slot labels, it guides the user through a fixed number of photos
/// (e.g. Plaque, Châssis, Avant, Arrière) using the shared
/// [PersistentCaptureView].  On completion, pops the Navigator and returns
/// a list of local file paths via the route result.
class StructuredCaptureScreen extends ConsumerStatefulWidget {
  /// Ordered labels for each required photo slot.
  final List<String> slotLabels;

  const StructuredCaptureScreen({
    super.key,
    this.slotLabels = const ['Plaque', 'Châssis', 'Avant', 'Arrière'],
  });

  @override
  ConsumerState<StructuredCaptureScreen> createState() =>
      _StructuredCaptureScreenState();
}

class _StructuredCaptureScreenState
    extends ConsumerState<StructuredCaptureScreen> {
  Future<void> _onComplete(
    List<String> filePaths,
    String? detectedVin,
    bool vinConfirmed,
  ) async {
    if (!mounted) return;
    Navigator.of(context).pop(filePaths);
  }

  Future<bool> _onWillPop() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: const Text('Quitter la capture ?',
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
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            PersistentCaptureView(
              config: CaptureSessionConfig(
                slotLabels: widget.slotLabels,
                minPhotos: widget.slotLabels.length,
                allowExtraPhotos: false,
                runVinOcrOnFirstPhoto: false,
                primaryActionLabel: "Terminer",
                onComplete: _onComplete,
              ),
            ),

            // Back button
            SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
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
