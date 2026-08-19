import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import '../theme/app_colors.dart';
import '../services/vin_ocr_service.dart';
import 'capture_session_config.dart';
import 'full_screen_camera_preview.dart';

/// Shared, full-screen persistent camera widget used by both Rapid Capture
/// and Structured Inspection flows.  Behaviour is driven entirely by the
/// supplied [CaptureSessionConfig].
class PersistentCaptureView extends StatefulWidget {
  final CaptureSessionConfig config;

  const PersistentCaptureView({super.key, required this.config});

  @override
  State<PersistentCaptureView> createState() => _PersistentCaptureViewState();
}

class _PersistentCaptureViewState extends State<PersistentCaptureView>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _cameraCtrl;
  bool _isInitialized = false;
  bool _isTakingPhoto = false;
  bool _flashEnabled = false;

  final List<String> _photoPaths = [];
  String? _detectedVin;
  bool _vinConfirmed = false;
  bool _isOcrRunning = false;

  VinOcrService? _ocrService;

  CaptureSessionConfig get _cfg => widget.config;

  /// Whether we are in slotted mode (structured inspection).
  bool get _isSlotted => _cfg.slotLabels != null;

  /// Maximum number of photos the user may take in slotted mode.
  int get _maxPhotos => _cfg.slotLabels?.length ?? 999;

  /// Whether the capture limit has been reached.
  bool get _captureLimitReached =>
      _isSlotted && !_cfg.allowExtraPhotos && _photoPaths.length >= _maxPhotos;

  // ── Lifecycle ──────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_cfg.runVinOcrOnFirstPhoto) {
      _ocrService = VinOcrService();
    }
    _initCamera();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraCtrl?.dispose();
    _ocrService?.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_cameraCtrl == null || !_cameraCtrl!.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      _cameraCtrl?.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  // ── Camera ─────────────────────────────────────────────────

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      _cameraCtrl = CameraController(
        _cameras.first,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await _cameraCtrl!.initialize();
      if (mounted) setState(() => _isInitialized = true);
    } catch (e) {
      debugPrint('[PersistentCapture] Camera init failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    if (_isTakingPhoto ||
        _cameraCtrl == null ||
        !_cameraCtrl!.value.isInitialized ||
        _captureLimitReached) return;

    setState(() => _isTakingPhoto = true);

    try {
      await _cameraCtrl!
          .setFlashMode(_flashEnabled ? FlashMode.torch : FlashMode.off);

      final XFile file = await _cameraCtrl!.takePicture();

      final dir = await getTemporaryDirectory();
      final outPath =
          '${dir.path}/cap_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final compressed = await FlutterImageCompress.compressAndGetFile(
        file.path,
        outPath,
        quality: 85,
        minWidth: 1920,
        minHeight: 1920,
      );
      if (compressed == null) throw Exception('Compress returned null');

      setState(() => _photoPaths.add(compressed.path));
      HapticFeedback.mediumImpact();

      // Trigger OCR on the first photo if configured
      if (_cfg.runVinOcrOnFirstPhoto && _photoPaths.length == 1) {
        _runOcr(compressed.path);
      }
    } catch (e) {
      debugPrint('[PersistentCapture] Take photo failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Erreur caméra : $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isTakingPhoto = false);
    }
  }

  void _runOcr(String path) async {
    if (!mounted || _ocrService == null) return;
    setState(() => _isOcrRunning = true);
    final vin = await _ocrService!.extractVinFromImage(path);
    if (mounted) {
      if (vin != null) {
        HapticFeedback.lightImpact();
      }
      setState(() {
        _detectedVin = vin;
        _vinConfirmed = vin != null;
        _isOcrRunning = false;
      });
    }
  }

  void _toggleFlash() => setState(() => _flashEnabled = !_flashEnabled);

  void _deleteLastPhoto() {
    if (_photoPaths.isEmpty) return;
    try {
      File(_photoPaths.last).delete().ignore();
    } catch (_) {}
    setState(() => _photoPaths.removeLast());
    if (_photoPaths.isEmpty) {
      setState(() {
        _detectedVin = null;
        _vinConfirmed = false;
      });
    }
  }

  Future<void> _onComplete() async {
    if (_photoPaths.length < _cfg.minPhotos) return;

    final shouldSubmit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Valider l\'inspection ?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Vous avez capturé ${_photoPaths.length} photo${_photoPaths.length > 1 ? 's' : ''}. Voulez-vous enregistrer et terminer ?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continuer à photographier', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Terminer'),
          ),
        ],
      ),
    );

    if (shouldSubmit == true) {
      await _cfg.onComplete(
        List.from(_photoPaths),
        _detectedVin,
        _vinConfirmed,
      );
    }
  }

  // ── Build ──────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) return _buildLoading();

    return Stack(
      fit: StackFit.expand,
      children: [
        // Camera Preview
        FullScreenCameraPreview(controller: _cameraCtrl!),

        // Top HUD (flash, back)
        _buildTopHud(),

        // Slot label overlay
        if (_isSlotted && !_captureLimitReached) _buildSlotLabel(),

        // VIN OCR Chip
        if (_cfg.runVinOcrOnFirstPhoto && _photoPaths.isNotEmpty)
          _buildVinChip(),

        // Bottom overlay (thumbnails + controls)
        _buildBottomOverlay(),
      ],
    );
  }

  Widget _buildLoading() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text('Initialisation caméra...',
              style: TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
  }

  // ── Top HUD ────────────────────────────────────────────────

  Widget _buildTopHud() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            // Flash toggle
            const Spacer(),
            GestureDetector(
              onTap: _toggleFlash,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _flashEnabled
                      ? Colors.amber.withValues(alpha: 0.25)
                      : Colors.black38,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  _flashEnabled ? LucideIcons.zap : LucideIcons.zapOff,
                  color: _flashEnabled ? Colors.amber : Colors.white,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Slot Label ─────────────────────────────────────────────

  Widget _buildSlotLabel() {
    final index = _photoPaths.length;
    final labels = _cfg.slotLabels!;
    if (index >= labels.length) return const SizedBox.shrink();

    return Positioned(
      top: MediaQuery.of(context).padding.top + 56,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF6366F1).withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
          ),
          child: Text(
            'Photo ${index + 1}/${labels.length} : ${labels[index]}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  // ── VIN Chip ───────────────────────────────────────────────

  Widget _buildVinChip() {
    final Widget inner;

    if (_isOcrRunning) {
      inner = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child:
                CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
          SizedBox(width: 8),
          Text('Lecture VIN...',
              style: TextStyle(color: Colors.white, fontSize: 12)),
        ],
      );
    } else if (_detectedVin != null) {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(_detectedVin!,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700)),
        ],
      );
    } else {
      inner = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.alertTriangle, color: Colors.white, size: 14),
          SizedBox(width: 6),
          Text('VIN non détecté',
              style: TextStyle(color: Colors.white, fontSize: 12)),
        ],
      );
    }

    final chipColor = _isOcrRunning
        ? const Color(0xFF6366F1)
        : (_detectedVin != null
            ? const Color(0xFF10B981)
            : const Color(0xFFD97706));

    return Positioned(
      bottom: 260,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: chipColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8)],
          ),
          child: inner,
        ),
      ),
    );
  }

  // ── Bottom Overlay ─────────────────────────────────────────

  Widget _buildBottomOverlay() {
    final int photoCount = _photoPaths.length;
    final bool canComplete = photoCount >= _cfg.minPhotos;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Colors.black, Colors.transparent],
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Thumbnails strip
            if (photoCount > 0) ...[
              SizedBox(
                height: 60,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photoCount,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (ctx, i) {
                    final isLast = i == photoCount - 1;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(_photoPaths[i]),
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 60,
                              height: 60,
                              color: Colors.grey[800],
                              child: const Icon(LucideIcons.image,
                                  color: Colors.white38),
                            ),
                          ),
                        ),
                        if (isLast)
                          Positioned(
                            top: -12,
                            right: -12,
                            child: GestureDetector(
                              onTap: _deleteLastPhoto,
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                width: 44,
                                height: 44,
                                alignment: Alignment.center,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Colors.red,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(LucideIcons.x,
                                      size: 10, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isSlotted
                    ? '$photoCount / $_maxPhotos photos'
                    : '$photoCount photo${photoCount > 1 ? 's' : ''}',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 12),
            ],

            // Main controls row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Shutter button
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: (_isTakingPhoto || _captureLimitReached)
                          ? null
                          : _takePhoto,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _captureLimitReached
                              ? Colors.white24
                              : (_isTakingPhoto ? Colors.white60 : Colors.white),
                          border: Border.all(color: Colors.white38, width: 4),
                        ),
                        child: _isTakingPhoto
                            ? const Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black38),
                              )
                            : Icon(
                                _captureLimitReached
                                    ? LucideIcons.check
                                    : LucideIcons.camera,
                                size: 28,
                                color: _captureLimitReached
                                    ? Colors.white54
                                    : Colors.black87,
                              ),
                      ),
                    ),
                  ),
                ),

                // Primary action button
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: canComplete ? _onComplete : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color:
                              canComplete ? AppColors.primary : Colors.grey[700],
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              canComplete
                                  ? LucideIcons.chevronRight
                                  : LucideIcons.lock,
                              color: Colors.white,
                              size: 22,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _cfg.primaryActionLabel,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
