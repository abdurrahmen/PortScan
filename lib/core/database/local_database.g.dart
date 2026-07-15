// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'local_database.dart';

// ignore_for_file: type=lint
class $PendingPhotoUploadsTable extends PendingPhotoUploads
    with TableInfo<$PendingPhotoUploadsTable, PendingPhotoUpload> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PendingPhotoUploadsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reserveEntryIdMeta = const VerificationMeta(
    'reserveEntryId',
  );
  @override
  late final GeneratedColumn<String> reserveEntryId = GeneratedColumn<String>(
    'reserve_entry_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _localFilePathMeta = const VerificationMeta(
    'localFilePath',
  );
  @override
  late final GeneratedColumn<String> localFilePath = GeneratedColumn<String>(
    'local_file_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _photoIndexMeta = const VerificationMeta(
    'photoIndex',
  );
  @override
  late final GeneratedColumn<int> photoIndex = GeneratedColumn<int>(
    'photo_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    reserveEntryId,
    localFilePath,
    photoIndex,
    status,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pending_photo_uploads';
  @override
  VerificationContext validateIntegrity(
    Insertable<PendingPhotoUpload> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('reserve_entry_id')) {
      context.handle(
        _reserveEntryIdMeta,
        reserveEntryId.isAcceptableOrUnknown(
          data['reserve_entry_id']!,
          _reserveEntryIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reserveEntryIdMeta);
    }
    if (data.containsKey('local_file_path')) {
      context.handle(
        _localFilePathMeta,
        localFilePath.isAcceptableOrUnknown(
          data['local_file_path']!,
          _localFilePathMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localFilePathMeta);
    }
    if (data.containsKey('photo_index')) {
      context.handle(
        _photoIndexMeta,
        photoIndex.isAcceptableOrUnknown(data['photo_index']!, _photoIndexMeta),
      );
    } else if (isInserting) {
      context.missing(_photoIndexMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PendingPhotoUpload map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PendingPhotoUpload(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      reserveEntryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reserve_entry_id'],
      )!,
      localFilePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_file_path'],
      )!,
      photoIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}photo_index'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $PendingPhotoUploadsTable createAlias(String alias) {
    return $PendingPhotoUploadsTable(attachedDatabase, alias);
  }
}

class PendingPhotoUpload extends DataClass
    implements Insertable<PendingPhotoUpload> {
  final String id;
  final String reserveEntryId;
  final String localFilePath;
  final int photoIndex;
  final String status;
  final DateTime createdAt;
  const PendingPhotoUpload({
    required this.id,
    required this.reserveEntryId,
    required this.localFilePath,
    required this.photoIndex,
    required this.status,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['reserve_entry_id'] = Variable<String>(reserveEntryId);
    map['local_file_path'] = Variable<String>(localFilePath);
    map['photo_index'] = Variable<int>(photoIndex);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  PendingPhotoUploadsCompanion toCompanion(bool nullToAbsent) {
    return PendingPhotoUploadsCompanion(
      id: Value(id),
      reserveEntryId: Value(reserveEntryId),
      localFilePath: Value(localFilePath),
      photoIndex: Value(photoIndex),
      status: Value(status),
      createdAt: Value(createdAt),
    );
  }

  factory PendingPhotoUpload.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PendingPhotoUpload(
      id: serializer.fromJson<String>(json['id']),
      reserveEntryId: serializer.fromJson<String>(json['reserveEntryId']),
      localFilePath: serializer.fromJson<String>(json['localFilePath']),
      photoIndex: serializer.fromJson<int>(json['photoIndex']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'reserveEntryId': serializer.toJson<String>(reserveEntryId),
      'localFilePath': serializer.toJson<String>(localFilePath),
      'photoIndex': serializer.toJson<int>(photoIndex),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  PendingPhotoUpload copyWith({
    String? id,
    String? reserveEntryId,
    String? localFilePath,
    int? photoIndex,
    String? status,
    DateTime? createdAt,
  }) => PendingPhotoUpload(
    id: id ?? this.id,
    reserveEntryId: reserveEntryId ?? this.reserveEntryId,
    localFilePath: localFilePath ?? this.localFilePath,
    photoIndex: photoIndex ?? this.photoIndex,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
  );
  PendingPhotoUpload copyWithCompanion(PendingPhotoUploadsCompanion data) {
    return PendingPhotoUpload(
      id: data.id.present ? data.id.value : this.id,
      reserveEntryId: data.reserveEntryId.present
          ? data.reserveEntryId.value
          : this.reserveEntryId,
      localFilePath: data.localFilePath.present
          ? data.localFilePath.value
          : this.localFilePath,
      photoIndex: data.photoIndex.present
          ? data.photoIndex.value
          : this.photoIndex,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PendingPhotoUpload(')
          ..write('id: $id, ')
          ..write('reserveEntryId: $reserveEntryId, ')
          ..write('localFilePath: $localFilePath, ')
          ..write('photoIndex: $photoIndex, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    reserveEntryId,
    localFilePath,
    photoIndex,
    status,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PendingPhotoUpload &&
          other.id == this.id &&
          other.reserveEntryId == this.reserveEntryId &&
          other.localFilePath == this.localFilePath &&
          other.photoIndex == this.photoIndex &&
          other.status == this.status &&
          other.createdAt == this.createdAt);
}

class PendingPhotoUploadsCompanion extends UpdateCompanion<PendingPhotoUpload> {
  final Value<String> id;
  final Value<String> reserveEntryId;
  final Value<String> localFilePath;
  final Value<int> photoIndex;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const PendingPhotoUploadsCompanion({
    this.id = const Value.absent(),
    this.reserveEntryId = const Value.absent(),
    this.localFilePath = const Value.absent(),
    this.photoIndex = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PendingPhotoUploadsCompanion.insert({
    required String id,
    required String reserveEntryId,
    required String localFilePath,
    required int photoIndex,
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       reserveEntryId = Value(reserveEntryId),
       localFilePath = Value(localFilePath),
       photoIndex = Value(photoIndex);
  static Insertable<PendingPhotoUpload> custom({
    Expression<String>? id,
    Expression<String>? reserveEntryId,
    Expression<String>? localFilePath,
    Expression<int>? photoIndex,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (reserveEntryId != null) 'reserve_entry_id': reserveEntryId,
      if (localFilePath != null) 'local_file_path': localFilePath,
      if (photoIndex != null) 'photo_index': photoIndex,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PendingPhotoUploadsCompanion copyWith({
    Value<String>? id,
    Value<String>? reserveEntryId,
    Value<String>? localFilePath,
    Value<int>? photoIndex,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return PendingPhotoUploadsCompanion(
      id: id ?? this.id,
      reserveEntryId: reserveEntryId ?? this.reserveEntryId,
      localFilePath: localFilePath ?? this.localFilePath,
      photoIndex: photoIndex ?? this.photoIndex,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (reserveEntryId.present) {
      map['reserve_entry_id'] = Variable<String>(reserveEntryId.value);
    }
    if (localFilePath.present) {
      map['local_file_path'] = Variable<String>(localFilePath.value);
    }
    if (photoIndex.present) {
      map['photo_index'] = Variable<int>(photoIndex.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PendingPhotoUploadsCompanion(')
          ..write('id: $id, ')
          ..write('reserveEntryId: $reserveEntryId, ')
          ..write('localFilePath: $localFilePath, ')
          ..write('photoIndex: $photoIndex, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppLocalDatabase extends GeneratedDatabase {
  _$AppLocalDatabase(QueryExecutor e) : super(e);
  $AppLocalDatabaseManager get managers => $AppLocalDatabaseManager(this);
  late final $PendingPhotoUploadsTable pendingPhotoUploads =
      $PendingPhotoUploadsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [pendingPhotoUploads];
}

typedef $$PendingPhotoUploadsTableCreateCompanionBuilder =
    PendingPhotoUploadsCompanion Function({
      required String id,
      required String reserveEntryId,
      required String localFilePath,
      required int photoIndex,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });
typedef $$PendingPhotoUploadsTableUpdateCompanionBuilder =
    PendingPhotoUploadsCompanion Function({
      Value<String> id,
      Value<String> reserveEntryId,
      Value<String> localFilePath,
      Value<int> photoIndex,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$PendingPhotoUploadsTableFilterComposer
    extends Composer<_$AppLocalDatabase, $PendingPhotoUploadsTable> {
  $$PendingPhotoUploadsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reserveEntryId => $composableBuilder(
    column: $table.reserveEntryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get photoIndex => $composableBuilder(
    column: $table.photoIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PendingPhotoUploadsTableOrderingComposer
    extends Composer<_$AppLocalDatabase, $PendingPhotoUploadsTable> {
  $$PendingPhotoUploadsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reserveEntryId => $composableBuilder(
    column: $table.reserveEntryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get photoIndex => $composableBuilder(
    column: $table.photoIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PendingPhotoUploadsTableAnnotationComposer
    extends Composer<_$AppLocalDatabase, $PendingPhotoUploadsTable> {
  $$PendingPhotoUploadsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get reserveEntryId => $composableBuilder(
    column: $table.reserveEntryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get localFilePath => $composableBuilder(
    column: $table.localFilePath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get photoIndex => $composableBuilder(
    column: $table.photoIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$PendingPhotoUploadsTableTableManager
    extends
        RootTableManager<
          _$AppLocalDatabase,
          $PendingPhotoUploadsTable,
          PendingPhotoUpload,
          $$PendingPhotoUploadsTableFilterComposer,
          $$PendingPhotoUploadsTableOrderingComposer,
          $$PendingPhotoUploadsTableAnnotationComposer,
          $$PendingPhotoUploadsTableCreateCompanionBuilder,
          $$PendingPhotoUploadsTableUpdateCompanionBuilder,
          (
            PendingPhotoUpload,
            BaseReferences<
              _$AppLocalDatabase,
              $PendingPhotoUploadsTable,
              PendingPhotoUpload
            >,
          ),
          PendingPhotoUpload,
          PrefetchHooks Function()
        > {
  $$PendingPhotoUploadsTableTableManager(
    _$AppLocalDatabase db,
    $PendingPhotoUploadsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PendingPhotoUploadsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PendingPhotoUploadsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PendingPhotoUploadsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> reserveEntryId = const Value.absent(),
                Value<String> localFilePath = const Value.absent(),
                Value<int> photoIndex = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingPhotoUploadsCompanion(
                id: id,
                reserveEntryId: reserveEntryId,
                localFilePath: localFilePath,
                photoIndex: photoIndex,
                status: status,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String reserveEntryId,
                required String localFilePath,
                required int photoIndex,
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PendingPhotoUploadsCompanion.insert(
                id: id,
                reserveEntryId: reserveEntryId,
                localFilePath: localFilePath,
                photoIndex: photoIndex,
                status: status,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PendingPhotoUploadsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppLocalDatabase,
      $PendingPhotoUploadsTable,
      PendingPhotoUpload,
      $$PendingPhotoUploadsTableFilterComposer,
      $$PendingPhotoUploadsTableOrderingComposer,
      $$PendingPhotoUploadsTableAnnotationComposer,
      $$PendingPhotoUploadsTableCreateCompanionBuilder,
      $$PendingPhotoUploadsTableUpdateCompanionBuilder,
      (
        PendingPhotoUpload,
        BaseReferences<
          _$AppLocalDatabase,
          $PendingPhotoUploadsTable,
          PendingPhotoUpload
        >,
      ),
      PendingPhotoUpload,
      PrefetchHooks Function()
    >;

class $AppLocalDatabaseManager {
  final _$AppLocalDatabase _db;
  $AppLocalDatabaseManager(this._db);
  $$PendingPhotoUploadsTableTableManager get pendingPhotoUploads =>
      $$PendingPhotoUploadsTableTableManager(_db, _db.pendingPhotoUploads);
}
