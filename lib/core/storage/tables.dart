import 'package:drift/drift.dart';

enum SourceKind {
  /// Opened in place by its real path.
  path,

  /// A share that had no real path, copied into `filesDir/imported/`.
  imported,
}

enum ScrollMode { continuous, paged }

/// One row per document the user has opened. The key is the SHA-256 of the
/// file, so moving or renaming a file keeps its reading position
/// (PLAN.md, design rule 2).
///
/// Indexes (schema v2): opening a file looks it up by path, and Recent sorts
/// by when it was opened.
@TableIndex(name: 'documents_path', columns: {#path})
@TableIndex(name: 'documents_last_opened_at', columns: {#lastOpenedAt})
class Documents extends Table {
  TextColumn get hash => text()();
  TextColumn get path => text()();
  TextColumn get sourceKind => textEnum<SourceKind>()();
  TextColumn get displayName => text()();
  IntColumn get sizeBytes => integer()();
  DateTimeColumn get mtime => dateTime()();
  IntColumn get pageCount => integer().nullable()();
  BoolColumn get hasTextLayer => boolean().nullable()();
  BoolColumn get isEncrypted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastOpenedAt => dateTime().nullable()();
  IntColumn get lastPage => integer().withDefault(const Constant(1))();
  RealColumn get lastZoom => real().nullable()();
  TextColumn get scrollMode => textEnum<ScrollMode>().nullable()();
  TextColumn get thumbPath => text().nullable()();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {hash};
}

/// A single row (id 0) used to restore the reader after Android kills the app.
class AppState extends Table {
  IntColumn get id => integer()();
  TextColumn get lastOpenDocHash => text().nullable()();
  BoolColumn get wasReading => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// A page the user bookmarked (schema v3). Keyed by the document's hash, like
/// its reading position, so bookmarks survive moving or renaming the file.
/// There is no foreign key: the repository moves and deletes bookmarks
/// together with their document.
class Bookmarks extends Table {
  TextColumn get hash => text()();

  /// 1-based, as everywhere else in the app.
  IntColumn get page => integer()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {hash, page};
}
