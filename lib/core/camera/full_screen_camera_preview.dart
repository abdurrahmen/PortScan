import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

class FullScreenCameraPreview extends StatelessWidget {
  final CameraController controller;

  /// If true, uses 1/aspectRatio instead of the raw sensor-reported value.
  /// The camera sensor reports its aspect ratio in landscape-native terms
  /// (e.g. 1.78 for 16:9) even when the phone is held in portrait —
  /// CameraPreview internally rotates the pixel content to match device
  /// orientation, but the BOX shape given to it must match that rotation
  /// too, or the content gets squeezed. Try true first; if the preview is
  /// still wrong, flip this to false and rebuild — this is a one-line test.
  final bool invertAspectRatio;

  const FullScreenCameraPreview({
    super.key,
    required this.controller,
    this.invertAspectRatio = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) return const SizedBox.shrink();

    final rawAspectRatio = controller.value.aspectRatio;
    final effectiveAspectRatio = invertAspectRatio ? (1 / rawAspectRatio) : rawAspectRatio;

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final screenHeight = constraints.maxHeight;

        debugPrint('[CAMERA DEBUG] Constraints received: $screenWidth x $screenHeight');
        debugPrint('[CAMERA DEBUG] Raw AR: $rawAspectRatio, Effective AR: $effectiveAspectRatio, Inverted: $invertAspectRatio');

        return ClipRect(
          child: SizedBox(
            width: screenWidth,
            height: screenHeight,
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: screenWidth,
                height: screenWidth / effectiveAspectRatio,
                child: CameraPreview(controller),
              ),
            ),
          ),
        );
      },
    );
  }
}
