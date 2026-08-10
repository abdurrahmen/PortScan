import 'dart:async';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../database/local_database.dart';
import '../services/session_service.dart';
import '../../data/repositories/repository_helpers.dart'; // import supabaseClient

class UploadQueueStatus {
  final int pendingCount;
  final int uploadingCount;
  final int failedCount;
  final int completedCount;

  UploadQueueStatus({
    required this.pendingCount,
    required this.uploadingCount,
    required this.failedCount,
    required this.completedCount,
  });
}

class UploadQueueWorker {
  final AppLocalDatabase db;
  final SupabaseClient supabase;
  final Ref ref;
  bool _isProcessing = false;
  StreamSubscription? _subscription;
  StreamSubscription? _connectivitySub;
  Timer? _timer;

  UploadQueueWorker({
    required this.db,
    required this.supabase,
    required this.ref,
  });

  void start() {
    _subscription = db.select(db.pendingPhotoUploads).watch().listen((rows) {
      final hasPending = rows.any((r) => r.status == 'pending' || r.status == 'failed');
      if (hasPending) {
        _processQueue();
      }
    });

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      if (_hasInternet(results)) {
        _processQueue();
      }
    });

    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      _processQueue();
    });

    _processQueue();
  }

  bool _hasInternet(dynamic results) {
    if (results is List) {
      return results.any((r) => r != ConnectivityResult.none);
    }
    return results != ConnectivityResult.none;
  }

  void dispose() {
    _subscription?.cancel();
    _connectivitySub?.cancel();
    _timer?.cancel();
  }

  Future<void> processQueue() => _processQueue();

  Future<void> _processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      while (true) {
        final pending = await (db.select(db.pendingPhotoUploads)
              ..where((t) => t.status.isIn(['pending', 'failed']))
              ..limit(5))
            .get();

        if (pending.isEmpty) break;

        // Process up to 3 uploads concurrently
        final batch = pending.take(3).toList();
        await Future.wait(batch.map((entry) => _uploadItem(entry)));

        // Throttle slightly between batches
        await Future.delayed(const Duration(milliseconds: 500));
      }
    } catch (e) {
      debugPrint('[UPLOAD WORKER] Error processing queue: $e');
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _uploadItem(PendingPhotoUpload entry) async {
    // Update local status to uploading
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.id.equals(entry.id)))
        .write(const PendingPhotoUploadsCompanion(status: Value('uploading')));

    try {
      final file = File(entry.localFilePath);
      if (!await file.exists()) {
        if (kDebugMode) debugPrint('[UPLOAD WORKER] Local file not found: ${entry.localFilePath}');
        await (db.update(db.pendingPhotoUploads)
              ..where((t) => t.id.equals(entry.id)))
            .write(const PendingPhotoUploadsCompanion(status: Value('failed')));
        return;
      }

      // 1. Compress Image
      final tempDir = await getTemporaryDirectory();
      final targetPath = '${tempDir.path}/compressed_${entry.id}.jpg';

      final compressed = await FlutterImageCompress.compressAndGetFile(
        entry.localFilePath,
        targetPath,
        quality: 75,
        minWidth: 1024,
        minHeight: 1024,
      );

      if (compressed == null) {
        throw Exception('Compression standard returned null');
      }

      final fileToUpload = File(compressed.path);

      // 2. Upload to Supabase Storage
      final session = ref.read(sessionProvider);
      final companyId = session?.companyId;
      if (companyId == null) {
        throw Exception('No active company ID in session');
      }

      final fileName = '${DateTime.now().millisecondsSinceEpoch}_${entry.reserveEntryId}_${entry.photoIndex}.jpg';
      final storagePath = '$companyId/reserve/$fileName';

      await supabase.storage
          .from('inspection-photos')
          .upload(storagePath, fileToUpload);

      final publicUrl = supabase.storage
          .from('inspection-photos')
          .getPublicUrl(storagePath);

      // 3. Mutate DB photos column
      await _updatePhotosArray(entry.reserveEntryId, publicUrl, entry.photoIndex);

      // 4. Mark completed in Drift
      await (db.update(db.pendingPhotoUploads)
            ..where((t) => t.id.equals(entry.id)))
          .write(const PendingPhotoUploadsCompanion(status: Value('done')));

      // 5. Cleanup local storage
      try {
        await fileToUpload.delete();
      } catch (_) {}
      try {
        await file.delete();
      } catch (_) {}

      if (kDebugMode) debugPrint('[UPLOAD WORKER] Upload successful: $publicUrl');
    } catch (e) {
      if (kDebugMode) debugPrint('[UPLOAD WORKER] Failed uploading item ${entry.id}: $e');
      await (db.update(db.pendingPhotoUploads)
            ..where((t) => t.id.equals(entry.id)))
          .write(const PendingPhotoUploadsCompanion(status: Value('failed')));
    }
  }

  Future<void> retryFailed() async {
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.status.equals('failed')))
        .write(const PendingPhotoUploadsCompanion(status: Value('pending')));
    processQueue();
  }

  Future<void> retrySingle(String id) async {
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.id.equals(id)))
        .write(const PendingPhotoUploadsCompanion(status: Value('pending')));
    processQueue();
  }

  Future<void> _updatePhotosArray(String reserveEntryId, String url, int index) async {
    await supabase.rpc(
      'append_reserve_photo',
      params: {
        'p_reserve_id': reserveEntryId,
        'p_photo_index': index,
        'p_url': url,
      },
    );
  }
}

final uploadQueueWorkerProvider = Provider<UploadQueueWorker>((ref) {
  final db = ref.watch(localDatabaseProvider);
  final worker = UploadQueueWorker(db: db, supabase: supabaseClient, ref: ref);
  worker.start();
  ref.onDispose(() => worker.dispose());
  return worker;
});

final uploadQueueStatusProvider = StreamProvider<UploadQueueStatus>((ref) {
  final db = ref.watch(localDatabaseProvider);
  return db.select(db.pendingPhotoUploads).watch().map((rows) {
    int pending = 0;
    int uploading = 0;
    int failed = 0;
    int done = 0;
    for (final row in rows) {
      if (row.status == 'pending') pending++;
      else if (row.status == 'uploading') uploading++;
      else if (row.status == 'failed') failed++;
      else if (row.status == 'done') done++;
    }
    return UploadQueueStatus(
      pendingCount: pending,
      uploadingCount: uploading,
      failedCount: failed,
      completedCount: done,
    );
  });
});
