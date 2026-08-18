import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';

/// In-memory cache for decoded base64 images to prevent expensive re-decoding
/// on every widget rebuild or scroll event.
class PhotoCache {
  PhotoCache._();
  static final PhotoCache instance = PhotoCache._();

  static const int _maxEntries = 200;
  final Map<String, Uint8List> _cache = {};
  final List<String> _keys = [];

  /// Get decoded bytes for a base64 data URI string with LRU caching.
  Uint8List? getBytes(String url) {
    if (!url.startsWith('data:image')) return null;

    if (_cache.containsKey(url)) {
      // Move key to the end for LRU order
      _keys.remove(url);
      _keys.add(url);
      return _cache[url];
    }

    try {
      final parts = url.split(',');
      if (parts.length == 2) {
        final bytes = base64Decode(parts[1]);
        if (_keys.length >= _maxEntries) {
          final oldestKey = _keys.removeAt(0);
          _cache.remove(oldestKey);
        }
        _keys.add(url);
        _cache[url] = bytes;
        return bytes;
      }
    } catch (_) {}

    return null;
  }

  void clear() {
    _cache.clear();
    _keys.clear();
  }
}

/// A fast thumbnail widget that handles base64 data URIs, local file paths,
/// and remote HTTP URLs with automatic caching and placeholder fallback.
class CachedPhotoThumbnail extends StatelessWidget {
  final String url;
  final double width;
  final double height;
  final double borderRadius;
  final BoxFit fit;
  final VoidCallback? onTap;

  const CachedPhotoThumbnail({
    super.key,
    required this.url,
    this.width = 48,
    this.height = 48,
    this.borderRadius = 8,
    this.fit = BoxFit.cover,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Widget content;

    if (url.startsWith('data:image')) {
      final bytes = PhotoCache.instance.getBytes(url);
      if (bytes != null) {
        content = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => _buildPlaceholder(),
        );
      } else {
        content = _buildPlaceholder();
      }
    } else if (url.startsWith('http')) {
      content = Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildPlaceholder(),
        loadingBuilder: (ctx, child, progress) {
          if (progress == null) return child;
          return Container(
            width: width,
            height: height,
            color: AppColors.border,
            child: const Center(
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            ),
          );
        },
      );
    } else {
      content = _buildPlaceholder();
    }

    final widget = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: content,
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: widget,
      );
    }
    return widget;
  }

  Widget _buildPlaceholder() {
    return Container(
      width: width,
      height: height,
      color: AppColors.border,
      child: const Icon(LucideIcons.image, size: 20, color: AppColors.textMuted),
    );
  }
}
