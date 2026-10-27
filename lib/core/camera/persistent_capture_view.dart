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
  bool _showShutterFlash = false;
  bool _showLevelGuide = true;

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

      // Explicitly select primary back camera
      final backCamera = _cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => _cameras.first,
      );

      _cameraCtrl = CameraController(
        backCamera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await _cameraCtrl!.initialize();

      // Reset to 1.0x optical zoom (ensures no default digital crop or telephoto lens)
      try {
        final minZoom = await _cameraCtrl!.getMinZoomLevel();
        await _cameraCtrl!.setZoomLevel(minZoom);
      } catch (_) {}

      if (mounted) setState(() => _isInitialized = true);
    } catch (e) {
      debugPrint('[PersistentCapture] Camera init failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    if (_isTakingPhoto ||
        _cameraCtrl == null ||
        !_cameraCtrl!.value.isInitialized ||
        _captureLimitReached) {
      return;
    }

    setState(() {
      _isTakingPhoto = true;
      _showShutterFlash = true;
    });

    Future.delayed(const Duration(milliseconds: 90), () {
      if (mounted) setState(() => _showShutterFlash = false);
    });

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
        quality: 75,
        minWidth: 1280,
        minHeight: 1280,
      );
      if (compressed == null) throw Exception('Compress returned null');

      setState(() => _photoPaths.add(compressed.path));
      HapticFeedback.heavyImpact();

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
        HapticFeedback.mediumImpact();
      }
      setState(() {
        _detectedVin = vin;
        _vinConfirmed = vin != null;
        _isOcrRunning = false;
      });
    }
  }

  void _toggleFlash() => setState(() => _flashEnabled = !_flashEnabled);
  void _toggleLevelGuide() => setState(() => _showLevelGuide = !_showLevelGuide);

  void _deletePhotoAtIndex(int index) {
    if (index < 0 || index >= _photoPaths.length) return;
    try {
      File(_photoPaths[index]).delete().ignore();
    } catch (_) {}
    setState(() => _photoPaths.removeAt(index));
    if (_photoPaths.isEmpty) {
      setState(() {
        _detectedVin = null;
        _vinConfirmed = false;
      });
    }
  }

  void _previewPhotoAtIndex(int index) {
    if (index < 0 || index >= _photoPaths.length) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF1E293B),
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Photo ${index + 1}/${_photoPaths.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, color: Colors.white70),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.file(
                  File(_photoPaths[index]),
                  fit: BoxFit.contain,
                  height: MediaQuery.of(context).size.height * 0.55,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    icon: const Icon(LucideIcons.trash2, color: Colors.redAccent, size: 18),
                    label: const Text('Supprimer', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _deletePhotoAtIndex(index);
                    },
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Continuer'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _deleteLastPhoto() {
    if (_photoPaths.isEmpty) return;
    _deletePhotoAtIndex(_photoPaths.length - 1);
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

        // Horizon level guide for straight inspection shots
        if (_showLevelGuide) _buildHorizonGuide(),

        // Shutter flash feedback animation
        if (_showShutterFlash)
          AnimatedOpacity(
            opacity: _showShutterFlash ? 0.65 : 0.0,
            duration: const Duration(milliseconds: 70),
            child: Container(color: Colors.white),
          ),

        // Top HUD (flash, back, level toggle)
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

  Widget _buildHorizonGuide() {
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: 160,
          height: 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 140,
                height: 1.5,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.75),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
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
            const Spacer(),
            // Horizon Level guide toggle
            GestureDetector(
              onTap: _toggleLevelGuide,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _showLevelGuide
                      ? const Color(0xFF10B981).withValues(alpha: 0.3)
                      : Colors.black38,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  LucideIcons.grid3x3,
                  color: _showLevelGuide ? const Color(0xFF34D399) : Colors.white,
                  size: 20,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Flash toggle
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
            color: const Color(0xFF6366F1).withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8)],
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
              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        ],
      );
    } else if (_detectedVin != null) {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 16),
          const SizedBox(width: 6),
          Text(_detectedVin!,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0)),
        ],
      );
    } else {
      inner = const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.alertTriangle, color: Colors.white, size: 15),
          SizedBox(width: 6),
          Text('VIN non détecté',
              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: chipColor,
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 10, offset: Offset(0, 3))],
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
                height: 64,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: photoCount,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (ctx, i) {
                    final isLast = i == photoCount - 1;
                    return GestureDetector(
                      onTap: () => _previewPhotoAtIndex(i),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white54, width: 1.5),
                            ),
                            child: ClipRRect(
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
                          ),
                          if (isLast)
                            Positioned(
                              top: -10,
                              right: -10,
                              child: GestureDetector(
                                onTap: _deleteLastPhoto,
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  alignment: Alignment.center,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: const BoxDecoration(
                                      color: Colors.red,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(LucideIcons.x,
                                        size: 12, color: Colors.white),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isSlotted
                    ? '$photoCount / $_maxPhotos photos'
                    : '$photoCount photo${photoCount > 1 ? 's' : ''}',
                style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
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
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _captureLimitReached
                              ? Colors.white24
                              : (_isTakingPhoto ? Colors.white60 : Colors.white),
                          border: Border.all(color: Colors.white54, width: 4),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black45,
                              blurRadius: 10,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: _isTakingPhoto
                            ? const Padding(
                                padding: EdgeInsets.all(22),
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5, color: Colors.black54),
                              )
                            : Icon(
                                _captureLimitReached
                                    ? LucideIcons.check
                                    : LucideIcons.camera,
                                size: 30,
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
                            horizontal: 20, vertical: 15),
                        decoration: BoxDecoration(
                          color:
                              canComplete ? AppColors.primary : Colors.grey[800],
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: canComplete
                              ? [
                                  BoxShadow(
                                    color: AppColors.primary.withValues(alpha: 0.4),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ]
                              : null,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              canComplete
                                  ? LucideIcons.chevronRight
                                  : LucideIcons.lock,
                              color: Colors.white,
                              size: 24,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _cfg.primaryActionLabel,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800),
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
