import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../utils/photo_cache.dart';

/// Full-screen zoomable photo gallery viewer with multi-touch pinch-to-zoom,
/// swipe navigation between photos, and support for base64 data URIs, local files,
/// and remote HTTP URLs.
class PhotoGalleryViewer extends StatefulWidget {
  final List<String> photoUrls;
  final int initialIndex;
  final String? title;

  const PhotoGalleryViewer({
    super.key,
    required this.photoUrls,
    this.initialIndex = 0,
    this.title,
  });

  static Future<void> show(
    BuildContext context, {
    required List<String> photoUrls,
    int initialIndex = 0,
    String? title,
  }) {
    if (photoUrls.isEmpty) return Future.value();
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: true,
        pageBuilder: (ctx, _, __) => PhotoGalleryViewer(
          photoUrls: photoUrls,
          initialIndex: initialIndex,
          title: title,
        ),
        transitionsBuilder: (ctx, anim, _, child) => FadeTransition(
          opacity: anim,
          child: child,
        ),
      ),
    );
  }

  @override
  State<PhotoGalleryViewer> createState() => _PhotoGalleryViewerState();
}

class _PhotoGalleryViewerState extends State<PhotoGalleryViewer> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.photoUrls.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildPhotoItem(String url) {
    Widget imageWidget;

    if (url.startsWith('data:image')) {
      final bytes = PhotoCache.instance.getBytes(url);
      if (bytes != null) {
        imageWidget = Image.memory(
          bytes,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _buildError(),
        );
      } else {
        imageWidget = _buildError();
      }
    } else if (url.startsWith('http')) {
      imageWidget = Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildError(),
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return const Center(
            child: CircularProgressIndicator(color: Colors.white70),
          );
        },
      );
    } else if (File(url).existsSync()) {
      imageWidget = Image.file(
        File(url),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _buildError(),
      );
    } else {
      imageWidget = _buildError();
    }

    return Center(
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4.0,
        child: imageWidget,
      ),
    );
  }

  Widget _buildError() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.imageOff, color: Colors.white54, size: 48),
          SizedBox(height: 12),
          Text(
            'Impossible de charger la photo',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.photoUrls.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Page view for swipe
          PageView.builder(
            controller: _pageController,
            itemCount: total,
            onPageChanged: (i) => setState(() => _currentIndex = i),
            itemBuilder: (ctx, index) => _buildPhotoItem(widget.photoUrls[index]),
          ),

          // Top App Bar / Controls
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Close button
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(LucideIcons.x, color: Colors.white, size: 22),
                      ),
                    ),

                    // Title & Counter
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        widget.title != null
                            ? '${widget.title} · ${_currentIndex + 1}/$total'
                            : '${_currentIndex + 1} / $total',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),

                    const SizedBox(width: 38), // Balance for close button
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
