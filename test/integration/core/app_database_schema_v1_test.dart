import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<AppDatabase> openInMemoryDb() async {
    final appDb = AppDatabase(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
      version: DatabaseSchemaV1.version,
    );
    await appDb.open();
    return appDb;
  }

  Future<({int unitId, int saleableProductId, int consumableProductId})>
  seedCatalog(Database db) async {
    const now = '2026-12-04T08:00:00.000';
    final unitId = await db.insert(DbTables.units, <String, Object?>{
      'name': 'حبة',
      'is_active': 1,
      'created_at': now,
    });
    final saleableId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'سكر أبيض',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 1500,
      'low_stock_threshold': 5000,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    final consumableId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'أكياس تغليف',
      'product_type': 'consumable',
      'unit_id': unitId,
      'selling_price_minor': null,
      'low_stock_threshold': 2000,
      'is_active': 1,
      'created_at': now,
      'updated_at': now,
    });
    return (
      unitId: unitId,
      saleableProductId: saleableId,
      consumableProductId: consumableId,
    );
  }

  group('DatabaseSchemaV1 & AppDatabase', () {
    test('creates all 10 tables with zero REAL columns and required indexes', () async {
      final appDb = await openInMemoryDb();
      try {
        final db = await appDb.database;

        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name",
        );
        final tableNames = tables.map((row) => row['name']! as String).toSet();
        expect(tableNames, equals(DbTables.v1Tables.toSet()));

        // Verify zero REAL/FLOAT/NUMERIC columns anywhere across all 10 tables.
        for (final table in DbTables.v1Tables) {
          final columns = await db.rawQuery('PRAGMA table_info($table);');
          expect(columns, isNotEmpty, reason: '$table should have columns');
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

        // Verify key indexes from database_analysis.md §6 exist.
        final indexes = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
        );
        final indexNames = indexes.map((row) => row['name']! as String).toSet();
        expect(
          indexNames,
          containsAll(<String>[
            'idx_units_name_unique',
            'idx_products_name',
            'idx_stock_movements_occurred_status',
            'idx_stock_movement_lines_product_movement',
            'idx_sales_occurred_status',
            'idx_sale_lines_product_sale',
            'idx_cash_transactions_occurred_status',
            'idx_cash_transactions_sale_id',
            'idx_cash_transactions_single_opening',
            'idx_documents_stock_movement_id',
            'idx_documents_cash_transaction_id',
            'idx_documents_sale_id',
          ]),
        );
      } finally {
        await appDb.close();
      }
    });

    test('seeds primary local user and initial app_settings', () async {
      final appDb = await openInMemoryDb();
      try {
        final db = await appDb.database;

        final users = await db.query(DbTables.users);
        expect(users, hasLength(1));
        expect(users.single['id'], 1);
        expect(users.single['display_name'], 'المستخدم الرئيسي');
        expect(users.single['is_active'], 1);

        final settingsRows = await db.query(DbTables.appSettings);
        final settings = <String, String>{
          for (final row in settingsRows)
            row['key']! as String: row['value']! as String,
        };
        expect(settings, <String, String>{
          'currency': 'YER',
          'schema_version': '1',
          'active_user_id': '1',
          'require_receipt_document': 'false',
        });
      } finally {
        await appDb.close();
      }
    });

    test(
      'enables PRAGMA foreign_keys = ON and rejects invalid foreign keys',
      () async {
        final appDb = await openInMemoryDb();
        try {
          final db = await appDb.database;

          final fkStatus = await db.rawQuery('PRAGMA foreign_keys;');
          expect(fkStatus.single.values.single, 1);

          // Invalid unit_id in products
          await expectLater(
            db.insert(DbTables.products, <String, Object?>{
              'name': 'منتج اختبار',
              'product_type': 'saleable',
              'unit_id': 999,
              'created_at': '2026-12-04T08:00:00.000',
              'updated_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Invalid created_by in stock_movements
          await expectLater(
            db.insert(DbTables.stockMovements, <String, Object?>{
              'movement_type': 'receipt',
              'direction': 'in',
              'occurred_at': '2026-12-04T08:00:00.000',
              'created_by': 999,
              'status': 'posted',
              'created_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Invalid movement_id / product_id in stock_movement_lines
          await expectLater(
            db.insert(DbTables.stockMovementLines, <String, Object?>{
              'movement_id': 999,
              'product_id': 999,
              'quantity': 1000,
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Invalid sale_id in documents
          await expectLater(
            db.insert(DbTables.documents, <String, Object?>{
              'sale_id': 999,
              'document_type': 'sale_receipt',
              'file_path': 'documents/2026/12/a.jpg',
              'created_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // ON DELETE RESTRICT prevents deleting a unit referenced by products
          final catalog = await seedCatalog(db);
          await expectLater(
            db.delete(
              DbTables.units,
              where: 'id = ?',
              whereArgs: <Object?>[catalog.unitId],
            ),
            throwsA(isA<DatabaseException>()),
          );
        } finally {
          await appDb.close();
        }
      },
    );

    test(
      'enforces trimmed unit uniqueness and product/sale_line rules',
      () async {
        final appDb = await openInMemoryDb();
        try {
          final db = await appDb.database;
          final catalog = await seedCatalog(db);

          // Duplicate unit with extra whitespace fails
          await expectLater(
            db.insert(DbTables.units, <String, Object?>{
              'name': '  حبة ',
              'is_active': 1,
              'created_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Consumable product cannot have selling_price_minor
          await expectLater(
            db.insert(DbTables.products, <String, Object?>{
              'name': 'كيس مستهلك',
              'product_type': 'consumable',
              'unit_id': catalog.unitId,
              'selling_price_minor': 100,
              'created_at': '2026-12-04T08:00:00.000',
              'updated_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Negative selling_price_minor and low_stock_threshold are rejected
          await expectLater(
            db.insert(DbTables.products, <String, Object?>{
              'name': 'سعر سالب',
              'product_type': 'saleable',
              'unit_id': catalog.unitId,
              'selling_price_minor': -1,
              'created_at': '2026-12-04T08:00:00.000',
              'updated_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );
          await expectLater(
            db.insert(DbTables.products, <String, Object?>{
              'name': 'حد سالب',
              'product_type': 'saleable',
              'unit_id': catalog.unitId,
              'low_stock_threshold': -1,
              'created_at': '2026-12-04T08:00:00.000',
              'updated_at': '2026-12-04T08:00:00.000',
            }),
            throwsA(isA<DatabaseException>()),
          );

          // Sale line referencing a consumable product is rejected by trigger
          final saleId = await db.insert(DbTables.sales, <String, Object?>{
            'invoice_number': 'INV-20261204-0001',
            'occurred_at': '2026-12-04T09:00:00.000',
            'created_by': 1,
            'status': 'posted',
            'total_minor': 1500,
            'created_at': '2026-12-04T09:00:00.000',
          });
          await expectLater(
            db.insert(DbTables.saleLines, <String, Object?>{
              'sale_id': saleId,
              'product_id': catalog.consumableProductId,
              'quantity': 1000,
              'unit_price_minor': 500,
              'line_total_minor': 500,
            }),
            throwsA(isA<DatabaseException>()),
          );
        } finally {
          await appDb.close();
        }
      },
    );

    test('enforces documents CHECK (exactly 1 FK) and UNIQUE (max 1 attachment)', () async {
      final appDb = await openInMemoryDb();
      try {
        final db = await appDb.database;
        const now = '2026-12-04T08:30:00.000';

        final movementId = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'receipt',
            'direction': 'in',
            'occurred_at': now,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        final cashId = await db.insert(
          DbTables.cashTransactions,
          <String, Object?>{
            'transaction_type': 'expense',
            'direction': 'out',
            'occurred_at': now,
            'amount_minor': 500,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        final saleId = await db.insert(DbTables.sales, <String, Object?>{
          'invoice_number': 'INV-20261204-0001',
          'occurred_at': now,
          'created_by': 1,
          'status': 'posted',
          'total_minor': 1000,
          'created_at': now,
        });

        // 0 non-null FKs rejected by CHECK
        await expectLater(
          db.insert(DbTables.documents, <String, Object?>{
            'document_type': 'receipt_slip',
            'file_path': 'documents/2026/12/zero.jpg',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // 2 non-null FKs rejected by CHECK
        await expectLater(
          db.insert(DbTables.documents, <String, Object?>{
            'stock_movement_id': movementId,
            'sale_id': saleId,
            'document_type': 'receipt_slip',
            'file_path': 'documents/2026/12/two.jpg',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // 1 attachment per source succeeds; 2nd attachment on same source fails
        await db.insert(DbTables.documents, <String, Object?>{
          'stock_movement_id': movementId,
          'document_type': 'receipt_slip',
          'file_path': 'documents/2026/12/m1.jpg',
          'created_at': now,
        });
        await expectLater(
          db.insert(DbTables.documents, <String, Object?>{
            'stock_movement_id': movementId,
            'document_type': 'receipt_slip',
            'file_path': 'documents/2026/12/m2.jpg',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        await db.insert(DbTables.documents, <String, Object?>{
          'cash_transaction_id': cashId,
          'document_type': 'expense_receipt',
          'file_path': 'documents/2026/12/c1.jpg',
          'created_at': now,
        });
        await expectLater(
          db.insert(DbTables.documents, <String, Object?>{
            'cash_transaction_id': cashId,
            'document_type': 'expense_receipt',
            'file_path': 'documents/2026/12/c2.jpg',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        await db.insert(DbTables.documents, <String, Object?>{
          'sale_id': saleId,
          'document_type': 'sale_receipt',
          'file_path': 'documents/2026/12/s1.jpg',
          'created_at': now,
        });
        await expectLater(
          db.insert(DbTables.documents, <String, Object?>{
            'sale_id': saleId,
            'document_type': 'sale_receipt',
            'file_path': 'documents/2026/12/s2.jpg',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );
      } finally {
        await appDb.close();
      }
    });

    test('triggers allow 0 quantity on opening, reject 0 on receipt/issue/sale, and enforce single opening per product', () async {
      final appDb = await openInMemoryDb();
      try {
        final db = await appDb.database;
        final catalog = await seedCatalog(db);
        const now = '2026-12-04T08:45:00.000';

        // Zero-quantity opening movement is allowed (ADR-003 zero-adoption)
        final opening1Id = await db.insert(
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
        await db.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': opening1Id,
          'product_id': catalog.saleableProductId,
          'quantity': 0,
        });

        // Second posted opening line for the SAME product is rejected
        final opening2Id = await db.insert(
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
        await expectLater(
          db.insert(DbTables.stockMovementLines, <String, Object?>{
            'movement_id': opening2Id,
            'product_id': catalog.saleableProductId,
            'quantity': 1000,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Even if original opening becomes reversed, second opening stays blocked
        await db.update(
          DbTables.stockMovements,
          <String, Object?>{'status': 'reversed'},
          where: 'id = ?',
          whereArgs: <Object?>[opening1Id],
        );
        await expectLater(
          db.insert(DbTables.stockMovementLines, <String, Object?>{
            'movement_id': opening2Id,
            'product_id': catalog.saleableProductId,
            'quantity': 1000,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Draft opening cannot bypass single-opening rule when updated to posted
        final draftOpeningId = await db.insert(
          DbTables.stockMovements,
          <String, Object?>{
            'movement_type': 'opening',
            'direction': 'in',
            'occurred_at': now,
            'created_by': 1,
            'status': 'draft',
            'created_at': now,
          },
        );
        await db.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': draftOpeningId,
          'product_id': catalog.saleableProductId,
          'quantity': 5000,
        });
        await expectLater(
          db.update(
            DbTables.stockMovements,
            <String, Object?>{'status': 'posted'},
            where: 'id = ?',
            whereArgs: <Object?>[draftOpeningId],
          ),
          throwsA(isA<DatabaseException>()),
        );

        // Different product CAN record its own opening balance
        await db.insert(DbTables.stockMovementLines, <String, Object?>{
          'movement_id': opening2Id,
          'product_id': catalog.consumableProductId,
          'quantity': 2000,
        });

        // Zero quantity rejected on receipt, issue, sale, and correction
        for (final pair in <(String, String)>[
          ('receipt', 'in'),
          ('issue', 'out'),
          ('sale', 'out'),
          ('correction', 'in'),
        ]) {
          final movId = await db.insert(
            DbTables.stockMovements,
            <String, Object?>{
              'movement_type': pair.$1,
              'direction': pair.$2,
              'occurred_at': now,
              'created_by': 1,
              'status': 'posted',
              'created_at': now,
            },
          );
          await expectLater(
            db.insert(DbTables.stockMovementLines, <String, Object?>{
              'movement_id': movId,
              'product_id': catalog.saleableProductId,
              'quantity': 0,
            }),
            throwsA(isA<DatabaseException>()),
            reason: '${pair.$1} must reject zero quantity',
          );
        }

        // Changing opening movement with quantity = 0 line to receipt is rejected
        await expectLater(
          db.update(
            DbTables.stockMovements,
            <String, Object?>{'movement_type': 'receipt'},
            where: 'id = ?',
            whereArgs: <Object?>[opening1Id],
          ),
          throwsA(isA<DatabaseException>()),
        );
      } finally {
        await appDb.close();
      }
    });

    test('enforces single opening cash transaction and positive non-opening cash amounts', () async {
      final appDb = await openInMemoryDb();
      try {
        final db = await appDb.database;
        const now = '2026-12-04T09:00:00.000';

        // Zero-amount cash opening allowed (ADR-003 zero-adoption)
        final openingCashId = await db.insert(
          DbTables.cashTransactions,
          <String, Object?>{
            'transaction_type': 'opening',
            'direction': 'in',
            'occurred_at': now,
            'amount_minor': 0,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );

        // Second non-draft opening cash transaction is rejected
        await expectLater(
          db.insert(DbTables.cashTransactions, <String, Object?>{
            'transaction_type': 'opening',
            'direction': 'in',
            'occurred_at': now,
            'amount_minor': 5000,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Reversed original opening still blocks a second opening
        await db.update(
          DbTables.cashTransactions,
          <String, Object?>{'status': 'reversed'},
          where: 'id = ?',
          whereArgs: <Object?>[openingCashId],
        );
        await expectLater(
          db.insert(DbTables.cashTransactions, <String, Object?>{
            'transaction_type': 'opening',
            'direction': 'in',
            'occurred_at': now,
            'amount_minor': 5000,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          }),
          throwsA(isA<DatabaseException>()),
        );

        // Zero amount rejected on sale, expense, bank_deposit, correction
        for (final pair in <(String, String)>[
          ('sale', 'in'),
          ('expense', 'out'),
          ('bank_deposit', 'out'),
          ('correction', 'out'),
        ]) {
          await expectLater(
            db.insert(DbTables.cashTransactions, <String, Object?>{
              'transaction_type': pair.$1,
              'direction': pair.$2,
              'occurred_at': now,
              'amount_minor': 0,
              'created_by': 1,
              'status': 'posted',
              'created_at': now,
            }),
            throwsA(isA<DatabaseException>()),
            reason: '${pair.$1} must reject zero amount_minor',
          );
        }

        // Updating a valid expense to amount_minor = 0 is rejected
        final expenseId = await db.insert(
          DbTables.cashTransactions,
          <String, Object?>{
            'transaction_type': 'expense',
            'direction': 'out',
            'occurred_at': now,
            'amount_minor': 1000,
            'created_by': 1,
            'status': 'posted',
            'created_at': now,
          },
        );
        await expectLater(
          db.update(
            DbTables.cashTransactions,
            <String, Object?>{'amount_minor': 0},
            where: 'id = ?',
            whereArgs: <Object?>[expenseId],
          ),
          throwsA(isA<DatabaseException>()),
        );
      } finally {
        await appDb.close();
      }
    });

    test('SqliteTransactionRunner commits atomically and rolls back completely on error', () async {
      final appDb = await openInMemoryDb();
      try {
        final runner = SqliteTransactionRunner(appDb);
        const now = '2026-12-04T09:30:00.000';

        // Failing transaction rolls back earlier writes cleanly
        await expectLater(
          runner.runInTransaction((tx) async {
            expect(tx, isA<SqliteTransactionContext>());
            final executor = tx.asExecutor;
            await executor.insert(DbTables.units, <String, Object?>{
              'name': 'كرتون',
              'is_active': 1,
              'created_at': now,
            });
            throw StateError('Simulated failure mid-transaction');
          }),
          throwsStateError,
        );

        final db = await appDb.database;
        expect(await db.query(DbTables.units), isEmpty);

        // Successful transaction commits atomically
        final createdUnitId = await runner.runInTransaction((tx) async {
          final executor = await appDb.executorFor(tx);
          return executor.insert(DbTables.units, <String, Object?>{
            'name': 'كيس',
            'is_active': 1,
            'created_at': now,
          });
        });

        final unitsAfterCommit = await db.query(DbTables.units);
        expect(unitsAfterCommit, hasLength(1));
        expect(unitsAfterCommit.single['id'], createdUnitId);

        // Nested runInTransaction isolates failures using SQLite SAVEPOINT
        await runner.runInTransaction((outerTx) async {
          await outerTx.asExecutor.insert(DbTables.units, <String, Object?>{
            'name': 'لتر',
            'is_active': 1,
            'created_at': now,
          });

          await expectLater(
            runner.runInTransaction((innerTx) async {
              await innerTx.asExecutor.insert(DbTables.units, <String, Object?>{
                'name': 'طن',
                'is_active': 1,
                'created_at': now,
              });
              throw StateError('Inner savepoint failure');
            }),
            throwsStateError,
          );
        });

        final finalUnits = await db.query(DbTables.units, orderBy: 'id ASC');
        expect(finalUnits.map((r) => r['name']).toList(), <String>[
          'كيس',
          'لتر',
        ]);
      } finally {
        await appDb.close();
      }
    });

    test('file-backed DB enables WAL, keeps foreign_keys ON across reopens, and runs transactional onUpgrade with snapshot hook', () async {
      final tempDir = Directory.systemTemp.createTempSync('ssms_db_test_');
      try {
        final paths = AppPaths.fromDirectory(tempDir);
        final dbPath = p.normalize(paths.databaseFilePath);

        // 1. Open v1 file-backed database
        final v1Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: DatabaseSchemaV1.version,
        );
        final rawV1 = await v1Db.open();
        final journalModes = await rawV1.rawQuery('PRAGMA journal_mode;');
        expect(
          (journalModes.single.values.single as String).toLowerCase(),
          'wal',
        );
        expect(
          (await rawV1.rawQuery('PRAGMA foreign_keys;')).single.values.single,
          1,
        );

        await rawV1.insert(DbTables.units, <String, Object?>{
          'name': 'كيلو',
          'is_active': 1,
          'created_at': '2026-12-04T10:00:00.000',
        });
        await v1Db.close();

        // 2. Reopen as v2 with failing onUpgrade -> must roll back completely
        final events = <String>[];
        final failingV2Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: 2,
          onBeforeUpgradeSnapshot: (db, path, oldVer, newVer) async {
            events.add('snapshot:$oldVer->$newVer:$path');
          },
          onUpgrade: (db, oldVer, newVer) async {
            events.add('upgrade:$oldVer->$newVer');
            await db.execute(
              'CREATE TABLE temp_v2_table (id INTEGER PRIMARY KEY);',
            );
            throw StateError('Simulated migration crash');
          },
        );
        await expectLater(failingV2Db.open(), throwsStateError);
        await failingV2Db.close();
        expect(events, <String>['snapshot:1->2:$dbPath', 'upgrade:1->2']);

        // Verify v1 state remained intact after failed upgrade
        final checkV1Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: DatabaseSchemaV1.version,
        );
        final reopenedV1 = await checkV1Db.open();
        expect(
          (await reopenedV1.rawQuery('PRAGMA user_version;'))
              .single
              .values
              .single,
          1,
        );
        expect(
          (await reopenedV1.rawQuery('PRAGMA foreign_keys;'))
              .single
              .values
              .single,
          1,
        );
        final v2TablesAfterFail = await reopenedV1.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'temp_v2_table'",
        );
        expect(v2TablesAfterFail, isEmpty);
        await checkV1Db.close();

        // 3. Reopen as v2 with succeeding onUpgrade -> applies atomically
        final successEvents = <String>[];
        final v2Db = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          version: 2,
          onBeforeUpgradeSnapshot: (db, path, oldVer, newVer) async {
            successEvents.add('snapshot:$oldVer->$newVer');
          },
          onUpgrade: (db, oldVer, newVer) async {
            successEvents.add('upgrade:$oldVer->$newVer');
            await db.execute(
              'CREATE TABLE v2_audit_notes (id INTEGER PRIMARY KEY, note TEXT NOT NULL);',
            );
          },
        );
        final openedV2 = await v2Db.open();
        expect(successEvents, <String>['snapshot:1->2', 'upgrade:1->2']);
        expect(
          (await openedV2.rawQuery('PRAGMA user_version;'))
              .single
              .values
              .single,
          2,
        );

        final schemaVerSetting = await openedV2.query(
          DbTables.appSettings,
          where: 'key = ?',
          whereArgs: <Object?>[AppSettingKeys.schemaVersion],
        );
        expect(schemaVerSetting.single['value'], '2');

        final unitsStillPresent = await openedV2.query(DbTables.units);
        expect(unitsStillPresent.single['name'], 'كيلو');
        await v2Db.close();
      } finally {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      }
    });
  });
}
