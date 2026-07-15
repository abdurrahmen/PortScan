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
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [PendingPhotoUploads])
class AppLocalDatabase extends _$AppLocalDatabase {
  AppLocalDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'portscan_local_db');
  }
}

final localDatabaseProvider = Provider<AppLocalDatabase>((ref) {
  final db = AppLocalDatabase();
  ref.onDispose(() => db.close());
  return db;
});
