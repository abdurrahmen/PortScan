import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/local_database.dart';

class SyncStatusCounts {
  final int pending;
  final int uploading;
  final int doneToday;
  final int failed;

  const SyncStatusCounts({
    required this.pending,
    required this.uploading,
    required this.doneToday,
    required this.failed,
  });
}

final syncStatusProvider = StreamProvider<SyncStatusCounts>((ref) {
  final db = ref.watch(localDatabaseProvider);
  return db.select(db.pendingPhotoUploads).watch().map((rows) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    int pending = 0;
    int uploading = 0;
    int failed = 0;
    int doneToday = 0;

    for (final row in rows) {
      if (row.status == 'pending') {
        pending++;
      } else if (row.status == 'uploading') {
        uploading++;
      } else if (row.status == 'failed') {
        failed++;
      } else if (row.status == 'done') {
        if (row.createdAt.isAfter(todayStart)) {
          doneToday++;
        }
      }
    }

    return SyncStatusCounts(
      pending: pending,
      uploading: uploading,
      doneToday: doneToday,
      failed: failed,
    );
  });
});

final failedUploadItemsProvider = StreamProvider<List<PendingPhotoUpload>>((ref) {
  final db = ref.watch(localDatabaseProvider);
  return (db.select(db.pendingPhotoUploads)..where((t) => t.status.equals('failed'))).watch();
});

final uploadingItemsProvider = StreamProvider<List<PendingPhotoUpload>>((ref) {
  final db = ref.watch(localDatabaseProvider);
  return (db.select(db.pendingPhotoUploads)..where((t) => t.status.equals('uploading'))).watch();
});

