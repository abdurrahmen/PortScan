import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

/// Renders the camera preview full-screen without distortion or zoom.
///
/// Strategy: size the [CameraPreview] at its native aspect ratio large enough
/// to completely cover the available space, then clip the overflow.  This gives
/// a "cover" effect identical to CSS `object-fit: cover` — the preview is
/// never stretched, never scaled up (so no quality loss), and never zoomed.
///
/// The key insight is that the `camera` plugin's [CameraPreview] widget
/// internally uses a [Texture] widget that maps 1:1 to the hardware sensor
/// output.  By giving it a size that overflows the screen on one axis (and
/// clipping with [ClipRect]), we get a perfectly sharp, un-zoomed, full-screen
/// preview.
class FullScreenCameraPreview extends StatelessWidget {
  final CameraController controller;

  const FullScreenCameraPreview({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final screenHeight = constraints.maxHeight;

        // The camera plugin reports previewSize in landscape-native dimensions
        // (e.g. 1920×1080 even when the device is in portrait).  When the
        // device is held in portrait, the actual rendered feed is rotated 90°,
        // so the effective portrait aspect ratio is height/width.
        final previewSize = controller.value.previewSize;
        if (previewSize == null) {
          return SizedBox(
            width: screenWidth,
            height: screenHeight,
            child: CameraPreview(controller),
          );
        }

        // In portrait: the visible width corresponds to the sensor's shorter
        // edge and the visible height to the longer edge.
        final double cameraAR = previewSize.height / previewSize.width;
        // cameraAR = portraitWidth / portraitHeight (e.g. 1080/1920 ≈ 0.5625)

        final double screenAR = screenWidth / screenHeight;

        // To "cover" the screen we need a box with aspect ratio == cameraAR
        // that is at least as wide AND as tall as the screen.
        double previewW, previewH;

        if (cameraAR > screenAR) {
          // Camera feed is wider (relative) than the screen.
          // Match heights → width will overflow → horizontal crop.
          previewH = screenHeight;
          previewW = screenHeight * cameraAR;
        } else {
          // Camera feed is taller (relative) than the screen.
          // Match widths → height will overflow → vertical crop.
          previewW = screenWidth;
          previewH = screenWidth / cameraAR;
        }

        return ClipRect(
          child: OverflowBox(
            maxWidth: previewW,
            maxHeight: previewH,
            alignment: Alignment.center,
            child: SizedBox(
              width: previewW,
              height: previewH,
              child: CameraPreview(controller),
            ),
          ),
        );
      },
    );
  }
}
