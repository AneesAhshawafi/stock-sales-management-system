import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('DatabaseSchemaV2 & v1->v2 Migration', () {
    test('creates fresh v2 schema with all 11 tables, zero REAL columns, default warehouse, and v2 settings', () async {
      final appDb = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
        version: DatabaseSchemaV2.version,
        onUpgrade: DatabaseSchemaV2.upgrade,
      );
      try {
        final db = await appDb.database;

        final userVer = (await db.rawQuery('PRAGMA user_version;'))
            .single
            .values
            .single;
        expect(userVer, DatabaseSchemaV2.version);
        expect(
          (await db.rawQuery('PRAGMA foreign_keys;')).single.values.single,
          1,
        );

        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        );
        final tableNames = tables.map((row) => row['name']! as String).toSet();
        expect(tableNames, equals(DbTables.all.toSet()));

        for (final table in DbTables.all) {
          final columns = await db.rawQuery('PRAGMA table_info($table);');
          expect(columns, isNotEmpty);
          for (final col in columns) {
            final type = (col['type'] as String).toUpperCase();
            expect(
              type == 'INTEGER' || type == 'TEXT',
              isTrue,
              reason:
                  '$table.${col['name']} must be INTEGER or TEXT, got $type',
            );
          }
        }

        final warehouses = await db.query(DbTables.warehouses);
        expect(warehouses, hasLength(1));
        expect(warehouses.single['id'], DatabaseSchemaV2.defaultWarehouseId);
        expect(
          warehouses.single['name'],
          DatabaseSchemaV2.defaultWarehouseName,
        );
        expect(warehouses.single['is_default'], 1);

        final settingsRows = await db.query(DbTables.appSettings);
        final settings = <String, String>{
          for (final row in settingsRows)
            row['key']! as String: row['value']! as String,
        };
        expect(settings[AppSettingKeys.schemaVersion], '2');
        expect(settings[AppSettingKeys.salesWarehouseId], '1');
        expect(settings[AppSettingKeys.enableCentralWorkingDate], 'true');
        expect(settings[AppSettingKeys.enableOperationDateReminder], 'true');
      } finally {
        await appDb.close();
      }
    });

    test('supports per-(product, warehouse) opening balances, transfer constraints, and unlimited documents per source', () async {
      final appDb = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
        version: DatabaseSchemaV2.version,
        onUpgrade: DatabaseSchemaV2.upgrade,
      );
      try {
        final db = await appDb.database;
        const now = '2026-12-08T08:00:00.000';

        final unitId = await db.insert(DbTables.units, <String, Object?>{
          'name': 'كرتون',
          'is_active': 1,
          'created_at': now,
        });
        final productId = await db.insert(DbTables.products, <String, Object?>{
          'name': 'حليب مجفف',
          'product_type': 'saleable',
          'unit_id': unitId,
          'selling_price_minor': 3000,
          'is_active': 1,
          'created_at': now,
          'updated_at': now,
        });
        final secondWarehouseId = await db.insert(
          DbTables.warehouses,
          <String, Object?>{
            'name': 'مخزن الفرع',
            'is_default': 0,
            'is_active': 1,
            'created_at': now,
            'updated_at': now,
          },
        );

        // Opening balance in warehouse 1 succeeds.
        final openW1 = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'opening',
            'direction': 'in',
            'warehouse_id': 1,
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        await db.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': openW1,
          'product_id': productId,
          'quantity': 10000,
        });

        // Same product opening balance in warehouse 2 ALSO succeeds!
        final openW2 = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'opening',
            'direction': 'in',
            'warehouse_id': secondWarehouseId,
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        await db.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': openW2,
          'product_id': productId,
          'quantity': 5000,
        });

        // Duplicate opening balance for SAME (product, warehouse 1) is blocked.
        final dupOpenW1 = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'opening',
            'direction': 'in',
            'warehouse_id': 1,
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        await expectLater(
          db.insert(DbTables.stockMovementLines, <String, Object?>{
            'movement_id': dupOpenW1,
            'product_id': productId,
            'quantity': 1000,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Transfer to same warehouse is rejected by CHECK constraint.
        await expectLater(
          db.insert(DbTables.stockMovements, <String, Object?>{
            'movement_type': 'transfer',
            'direction': 'out',
            'warehouse_id': 1,
            'target_warehouse_id': 1,
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Valid transfer between warehouse 1 -> warehouse 2 succeeds.
        final transferId = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'transfer',
            'direction': 'out',
            'warehouse_id': 1,
            'target_warehouse_id': secondWarehouseId,
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );

        // Unlimited documents per source succeeds!
        for (var i = 1; i <= 3; i++) {
          await db.insert(DbTables.documents, <String, Object?>{
            'stock_movement_id': transferId,
            'document_type': 'receipt_slip',
            'file_path': 'documents/2026/12/doc_$i.jpg',
            'created_at': now,
          });
        }
        final attached = await db.query(
          DbTables.documents,
          where: 'stock_movement_id = ?',
          whereArgs: <Object?>[transferId],
        );
        expect(attached, hasLength(3));
      } finally {
        await appDb.close();
      }
    });

    test('migrates populated v1 file-backed database to v2 cleanly without data loss or stale references', () async {
      final tempDir = Directory.systemTemp.createTempSync('ssms_v1_to_v2_');
      try {
        final paths = AppPaths.fromDirectory(tempDir);
        final dbPath = p.normalize(paths.databaseFilePath);
        const now = '2026-12-04T10:00:00.000';

        // 1. Create and populate a v1 database.
        final v1Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: DatabaseSchemaV1.version,
        );
        final rawV1 = await v1Db.open();
        final unitId = await rawV1.insert(DbTables.units, <String, Object?>{
          'name': 'كيلو',
          'is_active': 1,
          'created_at': now,
        });
        final productId = await rawV1.insert(
          DbTables.products,
          <String, Object?>{
            'name': 'سكر',
            'product_type': 'saleable',
            'unit_id': unitId,
            'selling_price_minor': 800,
            'is_active': 1,
            'created_at': now,
            'updated_at': now,
          },
        );
        final openId = await rawV1.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'opening',
            'direction': 'in',
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        await rawV1.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': openId,
          'product_id': productId,
          'quantity': 20000,
        });
        final saleId = await rawV1.insert(DbTables.sales, <String, Object?>{
          'invoice_number': 'INV-20261204-0001',
          'occurred_at': now,
          'created_by': 1,
          'status': 'posted',
          'total_minor': 1600,
          'created_at': now,
        });
        await rawV1.insert(DbTables.saleLines, <String, Object?>{
          'sale_id': saleId,
          'product_id': productId,
          'quantity': 2000,
          'unit_price_minor': 800,
          'line_total_minor': 1600,
        });
        final docId = await rawV1.insert(DbTables.documents, <String, Object?>{
          'sale_id': saleId,
          'document_type': 'sale_document',
          'file_path': 'documents/2026/12/v1_sale.jpg',
          'created_at': now,
        });
        await v1Db.close();

        // 2. Reopen using explicit v2 AppDatabase -> triggers v1->v2 migration.
        final v2Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: DatabaseSchemaV2.version,
          onUpgrade: DatabaseSchemaV2.upgrade,
        );
        final upgraded = await v2Db.open();

        expect(
          (await upgraded.rawQuery('PRAGMA user_version;'))
              .single
              .values
              .single,
          2,
        );
        expect(
          (await upgraded.rawQuery('PRAGMA foreign_keys;'))
              .single
              .values
              .single,
          1,
        );
        expect(
          (await upgraded.rawQuery('PRAGMA integrity_check;'))
              .single
              .values
              .single
              .toString()
              .toLowerCase(),
          'ok',
        );
        expect(await upgraded.rawQuery('PRAGMA foreign_key_check;'), isEmpty);

        // Verify no stale `_v1_old` table names remain anywhere in sqlite_master.
        final masterRows = await upgraded.rawQuery(
          "SELECT type, name, sql FROM sqlite_master WHERE sql IS NOT NULL",
        );
        for (final row in masterRows) {
          expect(
            row['sql'].toString(),
            isNot(contains('_v1_old')),
            reason: 'Stale reference found in ${row['type']} ${row['name']}',
          );
        }

        // Verify existing data survived intact and linked to warehouse 1.
        final migratedMovements = await upgraded.query(DbTables.stockMovements);
        expect(migratedMovements, hasLength(1));
        expect(migratedMovements.single['id'], openId);
        expect(migratedMovements.single['warehouse_id'], 1);

        final migratedSales = await upgraded.query(DbTables.sales);
        expect(migratedSales, hasLength(1));
        expect(migratedSales.single['id'], saleId);
        expect(migratedSales.single['warehouse_id'], 1);

        final migratedDocs = await upgraded.query(DbTables.documents);
        expect(migratedDocs, hasLength(1));
        expect(migratedDocs.single['id'], docId);
        expect(migratedDocs.single['sale_id'], saleId);

        // Verify attaching a 2nd document to the migrated v1 sale works now!
        await upgraded.insert(DbTables.documents, <String, Object?>{
          'sale_id': saleId,
          'document_type': 'sale_document',
          'file_path': 'documents/2026/12/v2_extra.jpg',
          'created_at': now,
        });
        expect(await upgraded.query(DbTables.documents), hasLength(2));

        await v2Db.close();
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
