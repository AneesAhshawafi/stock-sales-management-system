import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/features/inventory/data/datasources/warehouses_dao.dart';
import 'package:stock_sales_management_system/features/inventory/data/repositories/warehouses_repository_impl.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/create_warehouse_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_warehouses_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/rename_warehouse_usecase.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

void main() {
  sqfliteFfiInit();

  late AppDatabase appDatabase;
  late WarehousesRepositoryImpl repository;
  late GetWarehousesUseCase getWarehouses;
  late CreateWarehouseUseCase createWarehouse;
  late RenameWarehouseUseCase renameWarehouse;

  setUp(() async {
    appDatabase = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    await appDatabase.open();
    repository = WarehousesRepositoryImpl(dao: WarehousesDao(appDatabase));
    final clock = _FixedClock(DateTime(2026, 12, 8, 10, 0));
    getWarehouses = GetWarehousesUseCase(repository);
    createWarehouse = CreateWarehouseUseCase(repository, clock);
    renameWarehouse = RenameWarehouseUseCase(repository, clock);
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('seeds default warehouse, creates normalized warehouses, renames default/custom warehouses, and prevents duplicates', () async {
    final initial = await getWarehouses();
    expect(initial, hasLength(1));
    expect(initial.single.id, DatabaseSchemaV2.defaultWarehouseId);
    expect(initial.single.name, DatabaseSchemaV2.defaultWarehouseName);
    expect(initial.single.isDefault, isTrue);

    await expectLater(
      () => createWarehouse('   '),
      throwsA(isA<EmptyWarehouseNameFailure>()),
    );

    // Duplicate of default warehouse name with extra spaces/diacritics.
    await expectLater(
      () => createWarehouse('  المَخزن   الرئيسي  '),
      throwsA(isA<DuplicateWarehouseFailure>()),
    );

    final branch = await createWarehouse('  مخزن   الفرع  ');
    expect(branch.name, 'مخزن الفرع');
    expect(branch.isDefault, isFalse);
    expect(branch.isActive, isTrue);

    await expectLater(
      () => createWarehouse('مَخْزَن الفرع'),
      throwsA(isA<DuplicateWarehouseFailure>()),
    );

    // Default warehouse CAN be renamed, while rejecting duplicates.
    final renamedDefault = await renameWarehouse(
      warehouseId: DatabaseSchemaV2.defaultWarehouseId,
      rawName: 'المستودع المركزي',
    );
    expect(renamedDefault.name, 'المستودع المركزي');
    expect(renamedDefault.isDefault, isTrue);

    await expectLater(
      () =>
          renameWarehouse(warehouseId: branch.id, rawName: 'المستودع المركزي'),
      throwsA(isA<DuplicateWarehouseFailure>()),
    );

    final all = await getWarehouses();
    expect(all.map((w) => w.name).toList(), <String>[
      'المستودع المركزي',
      'مخزن الفرع',
    ]);
  });
}
