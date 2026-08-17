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
    // Recover any items stuck in 'uploading' from a previous session
    _recoverStaleUploads();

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

  /// Ensure the Supabase session is valid before attempting uploads.
  /// Proactively refreshes if the token expires within 60 seconds.
  /// This prevents 403 "row-level security policy" errors during long
  /// Rapid Capture sessions where the access token expires (~1 hour).
  Future<void> _ensureValidSession() async {
    try {
      final auth = Supabase.instance.client.auth;
      final session = auth.currentSession;

      if (session == null) {
        debugPrint('[AUTH] No session — signing in anonymously');
        await auth.signInAnonymously();
        return;
      }

      final expiresAt = session.expiresAt;
      if (expiresAt != null) {
        final expiry = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
        final now = DateTime.now();
        if (expiry.isBefore(now.add(const Duration(seconds: 60)))) {
          debugPrint('[AUTH] Session expired/expiring (expires=${expiry.toIso8601String()}, now=${now.toIso8601String()}) — refreshing');
          try {
            await auth.refreshSession();
            debugPrint('[AUTH] Session refreshed successfully');
          } catch (e) {
            debugPrint('[AUTH] Refresh failed, re-authenticating: $e');
            await auth.signInAnonymously();
          }
        }
      }
    } catch (e) {
      debugPrint('[AUTH] Error ensuring valid session: $e');
    }
  }

  /// Reset any item that's been stuck in 'uploading' for more than 2 minutes
  /// back to 'pending'. This handles app kills mid-upload and pre-existing
  /// stuck items (the exact scenario from the bug report).
  Future<void> _recoverStaleUploads() async {
    try {
      final staleThreshold = DateTime.now().subtract(const Duration(minutes: 2));
      final uploadingItems = await (db.select(db.pendingPhotoUploads)
            ..where((t) => t.status.equals('uploading')))
          .get();

      for (final item in uploadingItems) {
        // If lastAttemptAt is null (pre-migration items) or older than threshold, recover
        if (item.lastAttemptAt == null || item.lastAttemptAt!.isBefore(staleThreshold)) {
          debugPrint('[UPLOAD] Recovering stale upload: ${item.id}');
          await (db.update(db.pendingPhotoUploads)
                ..where((t) => t.id.equals(item.id)))
              .write(PendingPhotoUploadsCompanion(
                status: const Value('pending'),
                errorMessage: const Value('Récupéré après blocage'),
              ));
        }
      }
    } catch (e) {
      debugPrint('[UPLOAD] Error recovering stale uploads: $e');
    }
  }

  Future<void> _processQueue() async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      // Ensure auth token is valid before processing any uploads
      await _ensureValidSession();

      // Recover stale uploads at the start of each drain pass
      await _recoverStaleUploads();

      while (true) {
        final pending = await (db.select(db.pendingPhotoUploads)
              ..where((t) => t.status.isIn(['pending']))
              ..limit(5))
            .get();

        if (pending.isEmpty) break;

        debugPrint('[UPLOAD] Drain pass processing ${pending.length} items: ${pending.map((i) => "${i.id}(idx:${i.photoIndex})").join(", ")}');

        // Process up to 3 uploads concurrently, each with an outer safety-net timeout
        final batch = pending.take(3).toList();
        await Future.wait(
          batch.map((entry) => _uploadItem(entry).timeout(
            const Duration(seconds: 60),
            onTimeout: () async {
              debugPrint('[UPLOAD] Outer safety-net timeout for ${entry.id}');
              await (db.update(db.pendingPhotoUploads)
                    ..where((t) => t.id.equals(entry.id)))
                  .write(PendingPhotoUploadsCompanion(
                    status: const Value('failed'),
                    errorMessage: const Value('Timeout global (60s)'),
                  ));
            },
          )),
        );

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
    // Mark as uploading and record attempt time
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.id.equals(entry.id)))
        .write(PendingPhotoUploadsCompanion(
          status: const Value('uploading'),
          lastAttemptAt: Value(DateTime.now()),
        ));

    try {
      final file = File(entry.localFilePath);
      if (!await file.exists()) {
        debugPrint('[UPLOAD WORKER] Local file not found: ${entry.localFilePath}');
        await (db.update(db.pendingPhotoUploads)
              ..where((t) => t.id.equals(entry.id)))
            .write(const PendingPhotoUploadsCompanion(
              status: Value('failed'),
              errorMessage: Value('Fichier local introuvable'),
            ));
        return;
      }

      // 1. Compress Image (with timeout)
      final tempDir = await getTemporaryDirectory();
      final targetPath = '${tempDir.path}/compressed_${entry.id}.jpg';

      final compressed = await FlutterImageCompress.compressAndGetFile(
        entry.localFilePath,
        targetPath,
        quality: 75,
        minWidth: 1024,
        minHeight: 1024,
      ).timeout(const Duration(seconds: 30), onTimeout: () {
        throw Exception('Timeout lors de la compression image (30s)');
      });

      if (compressed == null) {
        throw Exception('Compression standard returned null');
      }

      final fileToUpload = File(compressed.path);

      // 2. Upload to Supabase Storage (with timeout)
      final session = ref.read(sessionProvider);
      final companyId = session?.companyId;
      if (companyId == null) {
        throw Exception('No active company ID in session');
      }

      final fileName = '${DateTime.now().millisecondsSinceEpoch}_${entry.reserveEntryId}_${entry.photoIndex}.jpg';
      final storagePath = '$companyId/reserve/$fileName';

      // Auth debug: log session state before each upload
      final currentSession = Supabase.instance.client.auth.currentSession;
      debugPrint('[AUTH] Pre-upload: session=${currentSession != null}, expiresAt=${currentSession?.expiresAt}, now=${DateTime.now().millisecondsSinceEpoch ~/ 1000}');

      await supabase.storage
          .from('inspection-photos')
          .upload(storagePath, fileToUpload)
          .timeout(const Duration(seconds: 30), onTimeout: () {
            throw Exception('Timeout lors de l\'upload vers Storage (30s)');
          });

      final publicUrl = supabase.storage
          .from('inspection-photos')
          .getPublicUrl(storagePath);

      // 3. Mutate DB photos column (with timeout)
      await _updatePhotosArray(entry.reserveEntryId, publicUrl, entry.photoIndex)
          .timeout(const Duration(seconds: 15), onTimeout: () {
            throw Exception('Timeout lors de l\'appel RPC append_reserve_photo (15s)');
          });

      // 4. Mark completed in Drift
      await (db.update(db.pendingPhotoUploads)
            ..where((t) => t.id.equals(entry.id)))
          .write(const PendingPhotoUploadsCompanion(
            status: Value('done'),
            errorMessage: Value(null),
          ));

      // 5. Cleanup local storage
      try {
        await fileToUpload.delete();
      } catch (_) {}
      try {
        await file.delete();
      } catch (_) {}

      debugPrint('[UPLOAD WORKER] Upload successful: $publicUrl');
    } catch (e, stackTrace) {
      debugPrint('[UPLOAD] Failed for ${entry.id}: $e\n$stackTrace');
      await (db.update(db.pendingPhotoUploads)
            ..where((t) => t.id.equals(entry.id)))
          .write(PendingPhotoUploadsCompanion(
            status: const Value('failed'),
            errorMessage: Value(e.toString()),
          ));
    }
  }

  Future<void> retryFailed() async {
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.status.equals('failed')))
        .write(const PendingPhotoUploadsCompanion(
          status: Value('pending'),
          errorMessage: Value(null),
        ));
    processQueue();
  }

  Future<void> retrySingle(String id) async {
    await (db.update(db.pendingPhotoUploads)
          ..where((t) => t.id.equals(id)))
        .write(const PendingPhotoUploadsCompanion(
          status: Value('pending'),
          errorMessage: Value(null),
        ));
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
