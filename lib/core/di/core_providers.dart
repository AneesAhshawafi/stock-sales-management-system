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

/// Lightweight monotonic counter used to invalidate cross-feature read
/// providers whenever a mutation commits without coupling feature modules.
class DataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Bumped whenever products or units are created, updated, or toggled.
final catalogVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumped whenever stock movements are posted or reversed.
final inventoryVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumped whenever cashbox transactions are posted or reversed.
final cashboxVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumped whenever sales invoices are posted or reversed.
final salesVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumped whenever local users or operational settings change.
final settingsVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumped whenever warehouses are created or renamed.
final warehousesVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumps all domain data version tokens (e.g. after restoring a backup).
void bumpAllDataVersions(Ref ref) {
  ref.read(catalogVersionProvider.notifier).bump();
  ref.read(inventoryVersionProvider.notifier).bump();
  ref.read(cashboxVersionProvider.notifier).bump();
  ref.read(salesVersionProvider.notifier).bump();
  ref.read(settingsVersionProvider.notifier).bump();
  ref.read(warehousesVersionProvider.notifier).bump();
}
