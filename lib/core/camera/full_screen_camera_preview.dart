import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

/// Renders the camera preview full-screen without distortion.
///
/// Strategy: render the [CameraPreview] at its native aspect ratio, then
/// uniformly scale it up so it completely covers the available space.
/// Overflow is clipped, giving a "cover" effect without any stretching.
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
        final screenAR = screenWidth / screenHeight;

        // The camera plugin reports previewSize in landscape-native dimensions
        // (e.g. 1920×1080 even in portrait). In portrait mode the actual
        // rendered preview is rotated 90°, so the portrait aspect ratio is
        // height/width of the reported size.
        final previewSize = controller.value.previewSize;
        if (previewSize == null) {
          return SizedBox(
            width: screenWidth,
            height: screenHeight,
            child: CameraPreview(controller),
          );
        }

        // previewSize.width is the larger dimension (landscape width)
        // previewSize.height is the smaller dimension (landscape height)
        // In portrait: preview width = previewSize.height, height = previewSize.width
        final previewW = previewSize.height; // portrait width
        final previewH = previewSize.width;  // portrait height
        final cameraAR = previewW / previewH;

        // Scale factor: we want the preview to completely COVER the screen.
        // If the camera is "taller" (narrower AR) than the screen, we scale
        // to match widths; if "wider", we scale to match heights.
        final double scale;
        if (cameraAR < screenAR) {
          // Camera is taller → match width, overflow height
          scale = screenWidth / (screenHeight * cameraAR);
        } else {
          // Camera is wider → match height, overflow width
          scale = (screenHeight * cameraAR) / screenWidth;
        }

        // Clamp scale to avoid excessive zoom (max 20% crop).
        // If the mismatch is extreme, accept some letterboxing rather than
        // zooming too far and losing image quality.
        final clampedScale = math.min(scale, 1.20);

        return ClipRect(
          child: SizedBox(
            width: screenWidth,
            height: screenHeight,
            child: Transform.scale(
              scale: clampedScale,
              alignment: Alignment.center,
              child: Center(
                child: AspectRatio(
                  aspectRatio: cameraAR,
                  child: CameraPreview(controller),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
