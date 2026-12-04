import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../data/app_paths.dart';
import '../database/app_database.dart';
import '../domain/clock.dart';
import '../domain/transaction_runner.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides the application's [Clock] abstraction for deterministic time reads.
final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Provides the root directory resolver used by [AppPaths.resolve].
///
/// Override in tests to isolate storage under a temporary directory.
final appRootDirectoryProvider = Provider<AppRootDirectoryProvider>(
  (ref) => const PathProviderRootDirectoryProvider(),
);

/// Provides the SQLite [DatabaseFactory] (`sqflite` at runtime).
///
/// Override in unit/integration tests with `databaseFactoryFfi`.
final databaseFactoryProvider = Provider<DatabaseFactory>(
  (ref) => databaseFactory,
);

/// Resolves persistent local paths for SQLite and relative `documents/` files.
final appPathsProvider = FutureProvider<AppPaths>((ref) {
  final rootDirProvider = ref.watch(appRootDirectoryProvider);
  return AppPaths.resolve(directoryProvider: rootDirProvider);
}, retry: _noRetry);

/// Provides the opened [AppDatabase] instance and closes it on container dispose.
final appDatabaseProvider = FutureProvider<AppDatabase>((ref) async {
  final paths = await ref.watch(appPathsProvider.future);
  final factory = ref.watch(databaseFactoryProvider);

  final appDatabase = AppDatabase(
    databaseFactory: factory,
    databasePath: paths.databaseFilePath,
  );
  ref.onDispose(appDatabase.close);

  await appDatabase.open();
  return appDatabase;
}, retry: _noRetry);

/// Provides the [TransactionRunner] backed by [AppDatabase].
final transactionRunnerProvider = FutureProvider<TransactionRunner>((
  ref,
) async {
  final appDatabase = await ref.watch(appDatabaseProvider.future);
  return SqliteTransactionRunner(appDatabase);
}, retry: _noRetry);
