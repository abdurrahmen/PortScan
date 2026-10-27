import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'local_database.g.dart';

class PendingPhotoUploads extends Table {
  TextColumn get id => text()();                 // local uuid
  TextColumn get reserveEntryId => text()();      // which reserve_inspections row this belongs to
  TextColumn get localFilePath => text()();
  IntColumn get photoIndex => integer()();        // position in the ordered array
  TextColumn get status => text().withDefault(const Constant('pending'))(); // pending | uploading | done | failed
  TextColumn get errorMessage => text().nullable()(); // real exception text on failure
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()(); // when upload was last attempted

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [PendingPhotoUploads])
class AppLocalDatabase extends _$AppLocalDatabase {
  AppLocalDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await customStatement('ALTER TABLE pending_photo_uploads ADD COLUMN error_message TEXT');
        await customStatement('ALTER TABLE pending_photo_uploads ADD COLUMN last_attempt_at INTEGER');
      }
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'portscan_local_db',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}

final localDatabaseProvider = Provider<AppLocalDatabase>((ref) {
  final db = AppLocalDatabase();
  ref.onDispose(() => db.close());
  return db;
});
