import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:desktop_drop/desktop_drop.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/responsive/responsive_layout.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../core/widgets/transiteur_picker.dart';
import '../../../data/repositories/vehicle_repository.dart';
import '../notifiers/import_notifier.dart';
import '../models/import_models.dart';
import 'review_screen.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key, this.onExit});

  /// Called when the user leaves the import page (AppBar back, Android
  /// system back, browser back).
  ///
  /// When the screen is embedded as a shell tab it is NOT its own route, so
  /// popping the navigator would remove the whole shell and leave an empty
  /// navigation stack. Shells therefore pass a callback that switches back to
  /// the Home tab. When `null` (screen pushed as a standalone route) the
  /// route itself is popped.
  final VoidCallback? onExit;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  bool _isDragging = false;
  bool _exitInProgress = false;

  /// Single entry point for every "back" gesture. Guards against re-entry
  /// (e.g. double back press while the confirmation dialog is open) and
  /// against using [context] after the widget was disposed.
  Future<void> _requestExit() async {
    if (_exitInProgress) return;
    _exitInProgress = true;
    try {
      // Read fresh state: the value captured in build() may be stale.
      final state = ref.read(importProvider);
      final notifier = ref.read(importProvider.notifier);
      final shouldLeave = await _handleBackNavigation(context, state, notifier);
      if (!shouldLeave || !mounted) return;
      final onExit = widget.onExit;
      if (onExit != null) {
        onExit();
      } else {
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
        } else {
          navigator.pushReplacementNamed('/');
        }
      }
    } finally {
      _exitInProgress = false;
    }
  }

  Future<bool> _handleBackNavigation(BuildContext context, ImportState state, ImportNotifier notifier) async {
    if (state.phase == ImportPhase.processing) {
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Abandonner l\'analyse ?'),
          content: const Text('Le traitement est en cours. Si vous quittez maintenant, les résultats seront perdus.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Annuler')),
            TextButton(
              onPressed: () {
                notifier.resetState();
                Navigator.of(ctx).pop(true);
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Abandonner'),
            ),
          ],
        ),
      );
      return shouldLeave ?? false;
    }
    if (state.fileQueue.isNotEmpty && state.phase == ImportPhase.idle) {
      final shouldLeave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Quitter l\'import ?'),
          content: Text('Vous avez ${state.fileQueue.length} fichier(s) en attente. Quitter annulera l\'import.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Rester')),
            TextButton(
              onPressed: () {
                notifier.resetState();
                Navigator.of(ctx).pop(true);
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Quitter'),
            ),
          ],
        ),
      );
      return shouldLeave ?? false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(importProvider);
    final notifier = ref.read(importProvider.notifier);

    // Listen for error messages (e.g. file selection or parsing failure)
    ref.listen<ImportState>(importProvider, (previous, next) {
      if (next.errorMessage != null &&
          next.errorMessage!.isNotEmpty &&
          next.errorMessage != previous?.errorMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.errorMessage!),
            backgroundColor: AppColors.error,
            duration: const Duration(seconds: 6),
          ),
        );
      }
    });

    // If processing is done, we could automatically go to review, 
    // but the state management usually handles the phase switch
    if (state.phase == ImportPhase.reviewing ||
        state.phase == ImportPhase.importing ||
        state.phase == ImportPhase.done) {
        return const ReviewScreen();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _requestExit();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: PSAppBar(
          title: 'Importation Documentaire',
          showBack: true,
          onBack: _requestExit,
        ),
        body: DropTarget(
          onDragEntered: (details) {
            if (state.phase == ImportPhase.idle) {
              setState(() => _isDragging = true);
            }
          },
          onDragExited: (details) {
            setState(() => _isDragging = false);
          },
          onDragDone: (details) async {
            setState(() => _isDragging = false);
            if (state.phase == ImportPhase.idle) {
              await notifier.addXFiles(details.files);
            }
          },
          child: Stack(
            children: [
              _buildContent(context, state, notifier),
              if (state.phase == ImportPhase.processing)
                _buildProcessingOverlay(context, state),
              if (_isDragging)
                _buildDragOverlay(),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomAction(context, state, notifier),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ImportState state, ImportNotifier notifier) {
    if (state.fileQueue.isEmpty && state.phase == ImportPhase.idle) {
      return _buildEmptyState(state, notifier);
    }

    return ResponsiveContent(
      maxWidth: 1000,
      padding: EdgeInsets.zero,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
        if (state.errorMessage != null && state.errorMessage!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(AppSpacing.base),
            margin: const EdgeInsets.only(bottom: AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.alertTriangle, size: 16, color: AppColors.error),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    state.errorMessage!,
                    style: AppTypography.body12.copyWith(color: AppColors.error),
                  ),
                ),
              ],
            ),
          ),
        ],
        // Compact drag & drop box above queue
        InkWell(
          onTap: notifier.pickFiles,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _isDragging ? AppColors.primary : AppColors.border,
                width: _isDragging ? 2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(LucideIcons.uploadCloud, size: 20, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Glissez d\'autres fichiers ou cliquez ici',
                        style: AppTypography.body13.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'PDF, JPG, PNG, WEBP, DOCX, CSV',
                        style: AppTypography.body12.copyWith(color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                const Icon(LucideIcons.plus, size: 18, color: AppColors.primary),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
           mainAxisAlignment: MainAxisAlignment.spaceBetween,
           children: [
             Text(
               'File d\'attente (${state.fileQueue.length})',
               style: AppTypography.heading20.copyWith(color: AppColors.textPrimary),
             ),
             if (state.phase == ImportPhase.idle)
               TextButton.icon(
                 onPressed: notifier.pickFiles,
                 icon: const Icon(LucideIcons.plus),
                 label: const Text('Parcourir'),
               ),
           ],
        ),
        const SizedBox(height: AppSpacing.sm),
        // Reminder banner about transiteur requirement
        Container(
          padding: const EdgeInsets.all(AppSpacing.base),
          decoration: BoxDecoration(
            color: AppColors.primarySubtle,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.info, size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Saisissez le nom du transitaire pour chaque fichier avant de lancer l\'analyse.',
                  style: AppTypography.body12.copyWith(color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ...List.generate(state.fileQueue.length, (i) {
          final file = state.fileQueue[i];
          return _FileQueueItem(
            file: file,
            index: i,
            notifier: notifier,
            onRemove: state.phase == ImportPhase.idle ? () => notifier.removeFile(i) : null,
          ).animate(delay: Duration(milliseconds: 30 * i)).fadeIn().slideX(begin: 0.05);
        }),
        const SizedBox(height: 80),
      ],
    ),
  );
  }

  Widget _buildEmptyState(ImportState state, ImportNotifier notifier) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContent(
          maxWidth: 680,
          padding: EdgeInsets.zero,
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (state.errorMessage != null && state.errorMessage!.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.alertTriangle, color: AppColors.error, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        state.errorMessage!,
                        style: AppTypography.body13.copyWith(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ── Drag & Drop Box ──────────────────────────────────────────
            InkWell(
              onTap: notifier.pickFiles,
              borderRadius: BorderRadius.circular(20),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity,
                constraints: const BoxConstraints(maxWidth: 580),
                padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 28),
                decoration: BoxDecoration(
                  color: _isDragging
                      ? AppColors.primary.withValues(alpha: 0.08)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _isDragging
                        ? AppColors.primary
                        : AppColors.primary.withValues(alpha: 0.35),
                    width: _isDragging ? 2.5 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: _isDragging ? 0.18 : 0.04),
                      blurRadius: _isDragging ? 24 : 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      scale: _isDragging ? 1.15 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        padding: const EdgeInsets.all(22),
                        decoration: BoxDecoration(
                          color: _isDragging ? AppColors.primary : AppColors.primarySubtle,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          _isDragging ? LucideIcons.fileDown : LucideIcons.uploadCloud,
                          size: 44,
                          color: _isDragging ? Colors.white : AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      _isDragging
                          ? 'Déposez vos fichiers ici !'
                          : 'Glissez & déposez vos fichiers ici',
                      textAlign: TextAlign.center,
                      style: AppTypography.heading20.copyWith(
                        color: _isDragging ? AppColors.primary : AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'ou cliquez pour parcourir les documents depuis votre appareil',
                      textAlign: TextAlign.center,
                      style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: notifier.pickFiles,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 15),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      icon: const Icon(LucideIcons.filePlus2, size: 20),
                      label: const Text(
                        'Sélectionner des fichiers',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _buildFormatPill('PDF'),
                        _buildFormatPill('Images (JPG, PNG)'),
                        _buildFormatPill('Word (DOCX)'),
                        _buildFormatPill('Excel / CSV'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.96, 0.96)),
        ),
      ),
    );
  }

  Widget _buildFormatPill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primarySubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(
          color: AppColors.primary,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildDragOverlay() {
    return Positioned.fill(
      child: Container(
        color: AppColors.primary.withValues(alpha: 0.92),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.fileDown, size: 56, color: AppColors.primary),
                const SizedBox(height: 16),
                Text(
                  'Déposez vos fichiers ici',
                  style: AppTypography.heading20.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ils seront ajoutés automatiquement à la file d\'import',
                  style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProcessingOverlay(BuildContext context, ImportState state) {
    return Container(
      color: Colors.black.withValues(alpha: 0.05),
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(32),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                    width: 60,
                    height: 60,
                    child: CircularProgressIndicator(strokeWidth: 5),
                ),
                const SizedBox(height: 24),
                Text(
                  'Extraction en cours...',
                  style: AppTypography.heading20.copyWith(color: AppColors.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(
                  state.processingStep ?? 'Traitement des documents...',
                  textAlign: TextAlign.center,
                  style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 24),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: state.totalProgress,
                    backgroundColor: AppColors.border,
                    minHeight: 8,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '${(state.totalProgress * 100).toInt()}% terminé',
                  style: AppTypography.labelSmall.copyWith(color: AppColors.primary),
                ),
              ],
            ),
          ),
        ).animate().fadeIn().scale(),
      ),
    );
  }

  Widget? _buildBottomAction(BuildContext context, ImportState state, ImportNotifier notifier) {
    if (state.fileQueue.isEmpty || state.phase == ImportPhase.processing) return null;

    final allReady = notifier.allFilesHaveTransiteur;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: ResponsiveContent(
          maxWidth: 1000,
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!allReady)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.alertTriangle, size: 14, color: AppColors.warning),
                      const SizedBox(width: 6),
                      Text(
                        'Renseignez le transitaire de chaque fichier pour continuer.',
                        style: AppTypography.body12.copyWith(color: AppColors.warning),
                      ),
                    ],
                  ),
                ),
              ElevatedButton(
                onPressed: allReady ? notifier.processQueue : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: AppColors.border,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Lancer l\'analyse', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileQueueItem extends ConsumerStatefulWidget {
  final ImportFile file;
  final int index;
  final ImportNotifier notifier;
  final VoidCallback? onRemove;

  const _FileQueueItem({
    required this.file,
    required this.index,
    required this.notifier,
    this.onRemove,
  });

  @override
  ConsumerState<_FileQueueItem> createState() => _FileQueueItemState();
}

class _FileQueueItemState extends ConsumerState<_FileQueueItem> {

  @override
  Widget build(BuildContext context) {
    // Collect distinct transiteurs from all existing vehicles
    final allVehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? [];
    final existingTransiteurs = allVehicles
        .map((v) => v.transiteur ?? '')
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final file = widget.file;
    final bool isPdf = file.name.toLowerCase().endsWith('.pdf');
    final Color statusColor = _getStatusColor(file.status);
    final bool isEditable = widget.onRemove != null; // idle phase only

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isEditable && file.transiteur.trim().isEmpty
              ? AppColors.warning
              : AppColors.border,
        ),
      ),
      child: Column(
        children: [
          // ── File header row ──────────────────────────────────────────
          IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 6,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(12),
                        bottomLeft: Radius.circular(12)),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Icon(
                    isPdf ? LucideIcons.fileText : LucideIcons.image,
                    color: AppColors.textSecondary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label
                            .copyWith(color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Text(
                            '${(file.sizeBytes / 1024 / 1024).toStringAsFixed(2)} MB',
                            style: AppTypography.body12
                                .copyWith(color: AppColors.textMuted),
                          ),
                          const SizedBox(width: 8),
                          Container(
                              width: 3,
                              height: 3,
                              decoration: const BoxDecoration(
                                  color: AppColors.textMuted,
                                  shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Text(
                            _getStatusLabel(file),
                            style: AppTypography.labelSmall.copyWith(
                                color: statusColor, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (widget.onRemove != null)
                  IconButton(
                      onPressed: widget.onRemove,
                      icon: const Icon(LucideIcons.x,
                          size: 18, color: AppColors.textMuted))
                else if (file.status == FileStatus.processing)
                  const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                else if (file.status == FileStatus.done)
                  const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: Icon(LucideIcons.checkCircle2,
                        color: AppColors.success, size: 20),
                  ),
              ],
            ),
          ),

          // ── Transiteur field ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: isEditable
                ? TransiteurPicker(
                    value: file.transiteur,
                    existingTransiteurs: existingTransiteurs,
                    isRequired: true,
                    onChanged: (val) =>
                        widget.notifier.setFileTransiteur(widget.index, val),
                  )
                : Row(
                    children: [
                      const Icon(LucideIcons.building2,
                          size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 8),
                      Text(
                        file.transiteur.isNotEmpty ? file.transiteur : '—',
                        style: AppTypography.body13.copyWith(
                          color: file.transiteur.isNotEmpty
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(FileStatus status) {
    switch (status) {
      case FileStatus.pending: return AppColors.textMuted;
      case FileStatus.processing: return AppColors.primary;
      case FileStatus.done: return AppColors.success;
      case FileStatus.error: return AppColors.error;
      case FileStatus.empty: return Colors.orange;
    }
  }

  String _getStatusLabel(ImportFile file) {
    switch (file.status) {
      case FileStatus.pending: return 'En attente';
      case FileStatus.processing: return 'Traitement...';
      case FileStatus.done: return '${file.vehiclesFound} véhicules trouvés';
      case FileStatus.error: return file.errorMessage ?? 'Erreur';
      case FileStatus.empty: return 'Aucun résultat';
    }
  }
}
