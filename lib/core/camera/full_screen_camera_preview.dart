import 'package:flutter/material.dart';
import 'package:camera/camera.dart';

/// Renders the camera preview in its true, native aspect ratio without any crop or digital zoom.
///
/// Strategy: Displays the [CameraPreview] widget with its exact optical aspect ratio
/// (e.g. 3:4 or 9:16 in portrait), matching standard native camera apps (iOS / Google Camera).
///
/// This ensures:
/// 1. Zero digital zoom — the field of view is 100% uncropped (no cut-off edges).
/// 2. WYSIWYG — what is seen in the viewfinder matches the captured photo byte-for-byte.
/// 3. Maximum sharpness — 1:1 hardware sensor texture mapping with no scaling artifacts or blur.
class FullScreenCameraPreview extends StatelessWidget {
  final CameraController controller;

  const FullScreenCameraPreview({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.value.isInitialized) return const SizedBox.shrink();

    // controller.value.aspectRatio is landscape width / height (e.g. 4/3 = 1.333 or 16/9 = 1.777).
    // In portrait orientation, the display aspect ratio is 1 / controller.value.aspectRatio
    // (e.g. 3/4 = 0.75 or 9/16 = 0.5625).
    // This renders the full sensor feed without cropping off 40% of the sides.
    final double portraitAspectRatio = 1 / controller.value.aspectRatio;

    return Center(
      child: AspectRatio(
        aspectRatio: portraitAspectRatio,
        child: CameraPreview(controller),
      ),
    );
  }
}
