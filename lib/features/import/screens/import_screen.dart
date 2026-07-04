import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../notifiers/import_notifier.dart';
import '../models/import_models.dart';
import 'review_screen.dart';

class ImportScreen extends ConsumerWidget {
  const ImportScreen({super.key});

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
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(importProvider);
    final notifier = ref.read(importProvider.notifier);

    // If processing is done, we could automatically go to review, 
    // but the state management usually handles the phase switch
    if (state.phase == ImportPhase.reviewing ||
        state.phase == ImportPhase.importing ||
        state.phase == ImportPhase.done) {
        return const ReviewScreen();
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _handleBackNavigation(context, state, notifier);
        if (shouldPop && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: const PSAppBar(title: 'Importation Documentaire', showBack: true),
        body: Stack(
          children: [
            _buildContent(context, state, notifier),
            if (state.phase == ImportPhase.processing)
              _buildProcessingOverlay(context, state),
          ],
        ),
        bottomNavigationBar: _buildBottomAction(context, state, notifier),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ImportState state, ImportNotifier notifier) {
    if (state.fileQueue.isEmpty && state.phase == ImportPhase.idle) {
      return _buildEmptyState(notifier);
    }

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.md),
      children: [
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
                 label: const Text('Ajouter'),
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
            border: Border.all(color: AppColors.primary.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.info, size: 16, color: AppColors.primary),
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
    );
  }

  Widget _buildEmptyState(ImportNotifier notifier) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.primarySubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(LucideIcons.sparkles, size: 48, color: AppColors.primary),
          ),
          const SizedBox(height: 24),
          Text(
            'Prêt à importer ?',
            style: AppTypography.heading24.copyWith(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              'Sélectionnez des BL, listes de colisage ou photos de véhicules pour extraire les VINs automatiquement.',
              textAlign: TextAlign.center,
              style: AppTypography.body16.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: notifier.pickFiles,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(LucideIcons.filePlus2),
            label: const Text('Sélectionner des fichiers', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ).animate().fadeIn(duration: 400.ms).scale(begin: const Offset(0.95, 0.95)),
    );
  }

  Widget _buildProcessingOverlay(BuildContext context, ImportState state) {
    return Container(
      color: Colors.black.withOpacity(0.05),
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
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!allReady)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(LucideIcons.alertTriangle, size: 14, color: AppColors.warning),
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
    );
  }
}

class _FileQueueItem extends StatefulWidget {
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
  State<_FileQueueItem> createState() => _FileQueueItemState();
}

class _FileQueueItemState extends State<_FileQueueItem> {
  late final TextEditingController _transiteurCtrl =
      TextEditingController(text: widget.file.transiteur);

  @override
  void dispose() {
    _transiteurCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
            child: Row(
              children: [
                Icon(LucideIcons.building2,
                    size: 14,
                    color: isEditable && file.transiteur.trim().isEmpty
                        ? AppColors.warning
                        : AppColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: isEditable
                      ? TextField(
                          controller: _transiteurCtrl,
                          style: AppTypography.body13
                              .copyWith(color: AppColors.textPrimary),
                          decoration: InputDecoration(
                            hintText: 'Transitaire * (obligatoire)',
                            hintStyle: AppTypography.body13.copyWith(
                              color: file.transiteur.trim().isEmpty
                                  ? AppColors.warning
                                  : AppColors.textMuted,
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(
                                color: file.transiteur.trim().isEmpty
                                    ? AppColors.warning
                                    : AppColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: BorderSide(
                                color: file.transiteur.trim().isEmpty
                                    ? AppColors.warning
                                    : AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                  color: AppColors.primary, width: 1.5),
                            ),
                          ),
                          onChanged: (val) {
                            widget.notifier
                                .setFileTransiteur(widget.index, val.trim());
                          },
                        )
                      : Text(
                          file.transiteur.isNotEmpty
                              ? file.transiteur
                              : '—',
                          style: AppTypography.body13.copyWith(
                            color: file.transiteur.isNotEmpty
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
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
