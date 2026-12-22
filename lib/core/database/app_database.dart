import 'dart:async';
import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../domain/transaction_runner.dart';
import 'database_schema_v1.dart';
import 'database_schema_v3.dart';

/// Optional callback invoked inside [AppDatabase]'s upgrade transaction before
/// any schema migration statements run.
typedef PreMigrationSnapshotCallback = Future<void> Function(
  Database db,
  String databasePath,
  int oldVersion,
  int newVersion,
);

/// Transactional migration handler invoked during `onUpgrade`.
typedef DatabaseUpgradeHandler = Future<void> Function(
  Database db,
  int oldVersion,
  int newVersion,
);

/// Internal [TransactionContext] carrying the active SQLite [DatabaseExecutor].
class SqliteTransactionContext implements TransactionContext {
  const SqliteTransactionContext(this.executor);

  /// Active SQLite transaction/database executor.
  final DatabaseExecutor executor;
}

/// Convenience extractor for data-layer repositories consuming an opaque
/// [TransactionContext].
extension SqliteTransactionContextX on TransactionContext {
  DatabaseExecutor get asExecutor {
    final self = this;
    if (self is SqliteTransactionContext) {
      return self.executor;
    }
    throw StateError('Expected SqliteTransactionContext, got $runtimeType.');
  }
}

/// Manages opening, configuring (`PRAGMA foreign_keys = ON`, WAL mode for file
/// databases), migrating, and closing the application's SQLite database.
///
/// Inject [databaseFactory] so runtime uses `sqflite` while tests inject
/// `sqflite_common_ffi` (`databaseFactoryFfi`).
class AppDatabase {
  AppDatabase({
    required this.databaseFactory,
    required this.databasePath,
    this.version = DatabaseSchemaV3.version,
    this.onBeforeUpgradeSnapshot,
    this.onUpgrade = DatabaseSchemaV3.upgrade,
  });

  final DatabaseFactory databaseFactory;
  final String databasePath;
  final int version;
  final PreMigrationSnapshotCallback? onBeforeUpgradeSnapshot;
  final DatabaseUpgradeHandler? onUpgrade;

  Database? _database;
  Future<Database>? _openingFuture;

  bool get isOpen => _database?.isOpen ?? false;

  /// Returns the open [Database] instance, opening and configuring it once on
  /// first access.
  Future<Database> get database {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return Future<Database>.value(existing);
    }
    final inFlight = _openingFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final opening = _openInternal();
    _openingFuture = opening;
    return opening;
  }

  /// Opens the database if not already open.
  Future<Database> open() => database;

  /// Returns either the transaction's [DatabaseExecutor] when [tx] is provided,
  /// or the open [Database] otherwise.
  Future<DatabaseExecutor> executorFor([TransactionContext? tx]) async {
    if (tx != null) {
      return tx.asExecutor;
    }
    return database;
  }

  /// Closes the database connection cleanly.
  Future<void> close() async {
    final inFlight = _openingFuture;
    if (inFlight != null) {
      try {
        final opened = await inFlight;
        if (opened.isOpen) {
          await opened.close();
        }
      } finally {
        _openingFuture = null;
        _database = null;
      }
      return;
    }

    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }

  Future<Database> _openInternal() async {
    try {
      if (!_isInMemoryPath(databasePath) && !databasePath.startsWith('file:')) {
        await File(databasePath).parent.create(recursive: true);
      }
      final db = await databaseFactory.openDatabase(
        databasePath,
        options: OpenDatabaseOptions(
          version: version,
          onConfigure: _handleConfigure,
          onCreate: _handleCreate,
          onUpgrade: _handleUpgrade,
          onOpen: _handleOpen,
        ),
      );
      _database = db;
      return db;
    } finally {
      _openingFuture = null;
    }
  }

  Future<void> _handleConfigure(Database db) async {
    if (!_isInMemoryPath(databasePath)) {
      // PRAGMA journal_mode returns a result row on SQLite, so rawQuery is
      // safer across Android SQLite API levels than execute().
      await db.rawQuery('PRAGMA journal_mode = WAL;');
      await db.execute('PRAGMA synchronous = NORMAL;');
    }
    await db.rawQuery('PRAGMA busy_timeout = 5000;');
  }

  Future<void> _handleOpen(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  Future<void> _handleCreate(Database db, int createdVersion) async {
    await DatabaseSchemaV1.createAll(db);
    if (createdVersion > DatabaseSchemaV1.version && onUpgrade != null) {
      await onUpgrade!(db, DatabaseSchemaV1.version, createdVersion);
      await _syncSchemaVersionSetting(db, createdVersion);
    }
  }

  Future<void> _handleUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (onBeforeUpgradeSnapshot != null) {
      await onBeforeUpgradeSnapshot!(db, databasePath, oldVersion, newVersion);
    }
    if (onUpgrade != null) {
      await onUpgrade!(db, oldVersion, newVersion);
    }
    await _syncSchemaVersionSetting(db, newVersion);
  }

  Future<void> _syncSchemaVersionSetting(Database db, int version) async {
    await db.rawInsert(
      'INSERT OR REPLACE INTO ${DbTables.appSettings} (key, value) VALUES (?, ?)',
      <Object?>[AppSettingKeys.schemaVersion, version.toString()],
    );
  }

  static bool _isInMemoryPath(String path) {
    return path == inMemoryDatabasePath || path.startsWith('file::memory:');
  }
}

/// [TransactionRunner] backed by [AppDatabase] and `sqflite` transactions.
///
/// Nested `runInTransaction` calls on the same runner within an active zone
/// reuse the active transaction with an isolated SQLite `SAVEPOINT` to avoid
/// `sqflite` nested-transaction deadlocks.
class SqliteTransactionRunner implements TransactionRunner {
  SqliteTransactionRunner(this._appDatabase);

  final AppDatabase _appDatabase;
  final Object _zoneKey = Object();
  int _savepointCounter = 0;

  @override
  Future<T> runInTransaction<T>(
    Future<T> Function(TransactionContext tx) action,
  ) async {
    final activeTx = Zone.current[_zoneKey];
    if (activeTx is SqliteTransactionContext) {
      final savepoint = 'sp_tx_${++_savepointCounter}';
      await activeTx.executor.execute('SAVEPOINT $savepoint;');
      try {
        final result = await action(activeTx);
        await activeTx.executor.execute('RELEASE SAVEPOINT $savepoint;');
        return result;
      } catch (_) {
        await activeTx.executor.execute('ROLLBACK TO SAVEPOINT $savepoint;');
        await activeTx.executor.execute('RELEASE SAVEPOINT $savepoint;');
        rethrow;
      }
    }

    final db = await _appDatabase.database;
    return db.transaction((txn) {
      final txContext = SqliteTransactionContext(txn);
      return runZoned(
        () => action(txContext),
        zoneValues: <Object, Object?>{_zoneKey: txContext},
      );
    });
  }
}
