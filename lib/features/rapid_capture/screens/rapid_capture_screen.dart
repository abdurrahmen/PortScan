import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/vin_ocr_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/repositories/reserve_repository.dart';

/// Persistent, full-screen camera interface for rapid bulk pre-capture.
/// Photos are compressed and queued locally; the UploadQueueWorker syncs
/// them to Supabase in the background without blocking the user.
class RapidCaptureScreen extends ConsumerStatefulWidget {
  const RapidCaptureScreen({super.key});

  @override
  ConsumerState<RapidCaptureScreen> createState() => _RapidCaptureScreenState();
}

class _RapidCaptureScreenState extends ConsumerState<RapidCaptureScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _cameraCtrl;
  bool _isInitialized = false;
  bool _isTakingPhoto = false;
  bool _flashEnabled = false;

  // Current vehicle session
  final List<String> _currentPhotoPaths = [];
  String? _detectedVin;
  bool _vinConfirmed = false;
  bool _isOcrRunning = false;

  // Session-level counters
  int _vehiclesCaptured = 0;

  final _ocrService = VinOcrService();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraCtrl?.dispose();
    _ocrService.dispose();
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

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) return;
      _cameraCtrl = CameraController(
        _cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await _cameraCtrl!.initialize();
      if (mounted) setState(() => _isInitialized = true);
    } catch (e) {
      debugPrint('[RapidCapture] Camera init failed: $e');
    }
  }

  Future<void> _takePhoto() async {
    if (_isTakingPhoto || _cameraCtrl == null || !_cameraCtrl!.value.isInitialized) return;

    setState(() => _isTakingPhoto = true);

    try {
      // Apply flash
      await _cameraCtrl!.setFlashMode(_flashEnabled ? FlashMode.torch : FlashMode.off);

      final XFile file = await _cameraCtrl!.takePicture();

      // Compress on device immediately
      final dir = await getTemporaryDirectory();
      final outPath = '${dir.path}/rc_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final compressed = await FlutterImageCompress.compressAndGetFile(
        file.path,
        outPath,
        quality: 75,
        minWidth: 1024,
        minHeight: 1024,
      );
      if (compressed == null) throw Exception('Compress returned null');

      setState(() {
        _currentPhotoPaths.add(compressed.path);
      });

      // Trigger OCR on first photo
      if (_currentPhotoPaths.length == 1) {
        _runOcr(compressed.path);
      }
    } catch (e) {
      debugPrint('[RapidCapture] Take photo failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur caméra : $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isTakingPhoto = false);
    }
  }

  void _runOcr(String path) async {
    if (!mounted) return;
    setState(() => _isOcrRunning = true);
    final vin = await _ocrService.extractVinFromImage(path);
    if (mounted) {
      setState(() {
        _detectedVin = vin;
        _vinConfirmed = vin != null;
        _isOcrRunning = false;
      });
    }
  }

  Future<void> _saveVehicleAndAdvance() async {
    if (_currentPhotoPaths.isEmpty) return;

    final session = ref.read(sessionProvider);
    if (session == null) return;

    final repo = ref.read(reserveRepositoryProvider);
    if (repo == null) return;

    try {
      await repo.addRapidCaptureItem(
        vin: _detectedVin,
        vinConfirmed: _vinConfirmed,
        localPhotoPaths: List.from(_currentPhotoPaths),
        employeeId: session.memberId,
        employeeName: session.memberName,
      );

      setState(() {
        _vehiclesCaptured++;
        _currentPhotoPaths.clear();
        _detectedVin = null;
        _vinConfirmed = false;
        _isOcrRunning = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur enregistrement: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<bool> _onWillPop() async {
    if (_currentPhotoPaths.isEmpty) return true;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1E),
        title: const Text('Quitter la capture ?', style: TextStyle(color: Colors.white)),
        content: Text(
          '${_currentPhotoPaths.length} photo(s) du véhicule en cours ne seront pas sauvegardées.',
          style: const TextStyle(color: Colors.white70),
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

  void _toggleFlash() => setState(() => _flashEnabled = !_flashEnabled);

  void _deleteLastPhoto() {
    if (_currentPhotoPaths.isEmpty) return;
    try {
      File(_currentPhotoPaths.last).delete().ignore();
    } catch (_) {}
    setState(() => _currentPhotoPaths.removeLast());
    if (_currentPhotoPaths.isEmpty) {
      setState(() {
        _detectedVin = null;
        _vinConfirmed = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: !_isInitialized
            ? _buildLoadingBody()
            : Stack(
                fit: StackFit.expand,
                children: [
                  // ── Camera Preview ──────────────────────────
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: SizedBox(
                        width: MediaQuery.of(context).size.width,
                        height: MediaQuery.of(context).size.width * _cameraCtrl!.value.aspectRatio,
                        child: CameraPreview(_cameraCtrl!),
                      ),
                    ),
                  ),

                  // ── Top HUD ──────────────────────────────────
                  _buildTopHud(),

                  // ── VIN OCR Chip ─────────────────────────────
                  if (_currentPhotoPaths.isNotEmpty)
                    _buildVinChip(),

                  // ── Bottom Overlay ────────────────────────────
                  _buildBottomOverlay(),
                ],
              ),
      ),
    );
  }

  Widget _buildLoadingBody() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: Colors.white),
          SizedBox(height: 16),
          Text(
            'Initialisation caméra...',
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHud() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            // Back button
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
                child: const Icon(LucideIcons.x, color: Colors.white, size: 20),
              ),
            ),
            const Spacer(),
            // Vehicle counter
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.car, color: Colors.white70, size: 14),
                  const SizedBox(width: 6),
                  Text(
                    '$_vehiclesCaptured enregistrés',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // Flash toggle
            GestureDetector(
              onTap: _toggleFlash,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _flashEnabled ? Colors.amber.withOpacity(0.25) : Colors.black38,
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

  Widget _buildVinChip() {
    final Widget inner;

    if (_isOcrRunning) {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: const [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
          SizedBox(width: 8),
          Text('Lecture VIN...', style: TextStyle(color: Colors.white, fontSize: 12)),
        ],
      );
    } else if (_detectedVin != null) {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.checkCircle2, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          Text(_detectedVin!, style: const TextStyle(color: Colors.white, fontSize: 12, fontFamily: 'monospace', fontWeight: FontWeight.w700)),
        ],
      );
    } else {
      inner = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.alertTriangle, color: Colors.white, size: 14),
          const SizedBox(width: 6),
          const Text('VIN non détecté', style: TextStyle(color: Colors.white, fontSize: 12)),
        ],
      );
    }

    final chipColor = _isOcrRunning
        ? const Color(0xFF6366F1)
        : (_detectedVin != null ? const Color(0xFF10B981) : const Color(0xFFD97706));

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
            boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 8)],
          ),
          child: inner,
        ),
      ),
    );
  }

  Widget _buildBottomOverlay() {
    final int photoCount = _currentPhotoPaths.length;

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
                            File(_currentPhotoPaths[i]),
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 60,
                              height: 60,
                              color: Colors.grey[800],
                              child: const Icon(LucideIcons.image, color: Colors.white38),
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
                                  child: const Icon(LucideIcons.x, size: 10, color: Colors.white),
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
                '$photoCount photo${photoCount > 1 ? 's' : ''}',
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
                      onTap: _isTakingPhoto ? null : _takePhoto,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isTakingPhoto ? Colors.white60 : Colors.white,
                          border: Border.all(color: Colors.white38, width: 4),
                        ),
                        child: _isTakingPhoto
                            ? const Padding(
                                padding: EdgeInsets.all(20),
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black38),
                              )
                            : const Icon(LucideIcons.camera, size: 28, color: Colors.black87),
                      ),
                    ),
                  ),
                ),

                // Suivant button
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: photoCount >= 1 ? _saveVehicleAndAdvance : null,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: photoCount >= 1 ? AppColors.primary : Colors.grey[700],
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.chevronRight, color: Colors.white, size: 22),
                            SizedBox(height: 2),
                            Text(
                              'Suivant',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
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
