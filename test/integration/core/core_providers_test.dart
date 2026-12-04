import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';

class _TempRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TempRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('core_providers_test_');
  });

  tearDown(() async {
    if (!tempDir.existsSync()) return;
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        tempDir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        if (attempt == 19) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
  });

  test('clockProvider returns SystemClock by default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final clock = container.read(clockProvider);
    expect(clock, isA<SystemClock>());
  });

  test('appPathsProvider, appDatabaseProvider, and transactionRunnerProvider wire cleanly and close on dispose', () async {
    final container = ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TempRootDirectoryProvider(tempDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
      ],
    );

    final paths = await container.read(appPathsProvider.future);
    expect(paths.rootPath, tempDir.path);
    expect(paths.databaseFilePath, endsWith('stock_sales.db'));

    final appDatabase = await container.read(appDatabaseProvider.future);
    expect(appDatabase.isOpen, isTrue);

    final txRunner = await container.read(transactionRunnerProvider.future);
    await txRunner.runInTransaction((tx) async {
      final executor = tx.asExecutor;
      await executor.insert(DbTables.units, <String, Object?>{
        'name': 'حبة',
        'is_active': 1,
        'created_at': '2026-12-04T09:00:00',
      });
    });

    final db = await appDatabase.database;
    final units = await db.query(DbTables.units);
    expect(units, hasLength(1));
    expect(units.single['name'], 'حبة');

    container.dispose();
    // Give asynchronous ref.onDispose callback a microtask turn to close.
    await Future<void>.delayed(Duration.zero);
    expect(appDatabase.isOpen, isFalse);
  });
}
