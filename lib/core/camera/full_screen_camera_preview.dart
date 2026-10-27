import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

/// Renders the camera preview using CameraPreview's own orientation-aware
/// aspect-ratio handling. Do NOT re-wrap CameraPreview in a manual
/// AspectRatio — it already applies one internally (checking real device
/// orientation, not just assuming portrait), and a second one on top of it
/// gets tight constraints and silently overrides the correct sizing.
///
/// Center is required here: PersistentCaptureView renders this inside a
/// Stack(fit: StackFit.expand), which imposes tight constraints on
/// non-positioned children. AspectRatio can't do anything useful under tight
/// constraints, so Center is what loosens them enough for CameraPreview's
/// internal AspectRatio to actually take effect.
class FullScreenCameraPreview extends StatelessWidget {
  final CameraController controller;

  const FullScreenCameraPreview({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) return const SizedBox.shrink();

    return Center(
      child: CameraPreview(controller),
    );
  }
}
