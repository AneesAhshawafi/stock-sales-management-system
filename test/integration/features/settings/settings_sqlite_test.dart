import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v3.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/settings/data/datasources/settings_dao.dart';
import 'package:stock_sales_management_system/features/settings/data/repositories/settings_repository_impl.dart';
import 'package:stock_sales_management_system/features/inventory/data/datasources/warehouses_dao.dart';
import 'package:stock_sales_management_system/features/inventory/data/repositories/warehouses_repository_impl.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/create_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/delete_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_app_settings_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_active_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_central_working_date_enabled_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_operation_date_reminder_enabled_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_require_receipt_document_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_sales_warehouse_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/toggle_user_active_usecase.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;
  late AppDatabase appDatabase;
  late SettingsRepositoryImpl repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ssms_settings_int_');
    dbPath = p.join(tempDir.path, 'stock_sales.db');
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    await appDatabase.open();
    repository = SettingsRepositoryImpl(dao: SettingsDao(appDatabase));
  });

  tearDown(() async {
    await appDatabase.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'persists user switching and require_receipt_document across reopen',
    () async {
      final getSettings = GetAppSettingsUseCase(repository);
      final createUser = CreateUserUseCase(repository);
      final setActiveUser = SetActiveUserUseCase(repository);
      final setRequireDoc = SetRequireReceiptDocumentUseCase(repository);

      final initial = await getSettings();
      expect(initial.activeUserId, LocalUser.defaultPrimaryUserId);
      expect(initial.requireReceiptDocument, isFalse);
      expect(initial.currency, 'YER');
      expect(initial.schemaVersion, DatabaseSchemaV3.version);
      expect(initial.salesWarehouseId, 1);
      expect(initial.enableCentralWorkingDate, isTrue);
      expect(initial.enableOperationDateReminder, isTrue);

      final warehousesRepo = WarehousesRepositoryImpl(
        dao: WarehousesDao(appDatabase),
      );
      final secondWarehouse = await warehousesRepo.createWarehouse(
        name: 'مخزن المبيعات 2',
        createdAt: DateTime(2026, 12, 8, 9),
      );
      await SetSalesWarehouseUseCase(repository)(secondWarehouse.id);
      await SetCentralWorkingDateEnabledUseCase(repository)(false);
      await SetOperationDateReminderEnabledUseCase(repository)(false);

      final created = await createUser('موظف المبيعات');
      await setActiveUser(created.id);
      await setRequireDoc(true);

      // Close and reopen database to verify SQLite persistence.
      await appDatabase.close();
      appDatabase = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      await appDatabase.open();
      repository = SettingsRepositoryImpl(dao: SettingsDao(appDatabase));

      final reopened = await GetAppSettingsUseCase(repository)();
      expect(reopened.activeUserId, created.id);
      expect(reopened.requireReceiptDocument, isTrue);
      expect(reopened.salesWarehouseId, secondWarehouse.id);
      expect(reopened.enableCentralWorkingDate, isFalse);
      expect(reopened.enableOperationDateReminder, isFalse);
    },
  );

  test(
    'prevents disabling active user and deleting ledger-referenced user',
    () async {
      final createUser = CreateUserUseCase(repository);
      final toggleActive = ToggleUserActiveUseCase(repository);
      final deleteUser = DeleteUserUseCase(repository);

      await expectLater(
        () => toggleActive(userId: 1, isActive: false),
        throwsA(isA<ValidationFailure>()),
      );

      final cashier = await createUser('أمين الصندوق');
      final db = await appDatabase.database;
      await db.insert(DbTables.cashTransactions, <String, Object?>{
        'transaction_type': 'opening',
        'direction': 'in',
        'occurred_at': '2026-12-04T10:00:00.000',
        'amount_minor': 5000,
        'created_by': cashier.id,
        'status': 'posted',
        'created_at': '2026-12-04T10:00:00.000',
      });

      await expectLater(
        () => deleteUser(cashier.id),
        throwsA(isA<CannotDeleteReferencedRecordFailure>()),
      );
    },
  );
}
