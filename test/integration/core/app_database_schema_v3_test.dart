import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v3.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/cashbox/data/datasources/cashbox_dao.dart';
import 'package:stock_sales_management_system/features/cashbox/data/repositories/cashbox_repository_impl.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/update_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/documents/data/datasources/documents_dao.dart';
import 'package:stock_sales_management_system/features/documents/data/repositories/documents_repository_impl.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_storage_contract.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/data/datasources/inventory_dao.dart';
import 'package:stock_sales_management_system/features/inventory/data/repositories/inventory_repository_impl.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line_input.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/record_sale_deduction_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/update_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/data/datasources/products_dao.dart';
import 'package:stock_sales_management_system/features/products_units/data/datasources/units_dao.dart';
import 'package:stock_sales_management_system/features/products_units/data/repositories/products_repository_impl.dart';
import 'package:stock_sales_management_system/features/products_units/data/repositories/units_repository_impl.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/create_unit_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/save_product_usecase.dart';
import 'package:stock_sales_management_system/features/reports/data/datasources/reports_dao.dart';
import 'package:stock_sales_management_system/features/reports/data/repositories/reports_repository_impl.dart';
import 'package:stock_sales_management_system/features/sales/data/datasources/sales_dao.dart';
import 'package:stock_sales_management_system/features/sales/data/repositories/sales_repository_impl.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line_input.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/create_and_post_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/reverse_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/update_sale_usecase.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);
  final DateTime nowValue;
  @override
  DateTime now() => nowValue;
}

class _NoopStorage implements DocumentStorageContract {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('DatabaseSchemaV3 & Product Variants End-to-End', () {
    test(
      'migrates populated v2 file-backed database to v3 without losing data',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('ssms_v3_mig_');
        final dbPath = p.join(tempDir.path, 'legacy_v2.db');
        try {
          final v2Db = AppDatabase(
            databaseFactory: databaseFactoryFfi,
            databasePath: dbPath,
            version: DatabaseSchemaV2.version,
            onUpgrade: DatabaseSchemaV2.upgrade,
          );
          final rawV2 = await v2Db.open();
          const now = '2026-12-10T10:00:00.000';
          final unitId = await rawV2.insert(DbTables.units, <String, Object?>{
            'name': 'حبة',
            'is_active': 1,
            'created_at': now,
          });
          await rawV2.insert(DbTables.products, <String, Object?>{
            'name': 'دجاج',
            'product_type': 'saleable',
            'unit_id': unitId,
            'selling_price_minor': 4500,
            'is_active': 1,
            'created_at': now,
            'updated_at': now,
          });
          await v2Db.close();

          final v3Db = AppDatabase(
            databaseFactory: databaseFactoryFfi,
            databasePath: dbPath,
          );
          final upgraded = await v3Db.open();
          expect(
            (await upgraded.rawQuery('PRAGMA user_version;'))
                .single
                .values
                .single,
            DatabaseSchemaV3.version,
          );
          final products = await upgraded.query(DbTables.products);
          expect(products, hasLength(1));
          expect(products.single['name'], 'دجاج');
          expect(products.single['parent_product_id'], isNull);

          final settings = await upgraded.query(
            DbTables.appSettings,
            where: 'key = ?',
            whereArgs: <Object?>[AppSettingKeys.schemaVersion],
          );
          expect(settings.single['value'], '3');
          await v3Db.close();
        } finally {
          await tempDir.delete(recursive: true);
        }
      },
    );

    test('variants deduct from parent stock on sale/issue/edit/reverse, block direct stock movements, and resolve ending balance to parent in reports', () async {
      final clock = _FixedClock(DateTime(2026, 12, 20, 10, 0));
      final appDb = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath,
      );
      try {
        await appDb.open();
        final txRunner = SqliteTransactionRunner(appDb);
        final unitsRepo = UnitsRepositoryImpl(UnitsDao(appDb));
        final productsRepo = ProductsRepositoryImpl(ProductsDao(appDb));
        final docsRepo = DocumentsRepositoryImpl(
          dao: DocumentsDao(appDb),
          storage: _NoopStorage(),
          transactionRunner: txRunner,
          clock: clock,
        );
        final commitDoc = CommitPendingDocumentUseCase(docsRepo);
        final inventoryRepo = InventoryRepositoryImpl(
          dao: InventoryDao(appDb),
          transactionRunner: txRunner,
          commitPendingDocumentUseCase: commitDoc,
          documentsRepository: docsRepo,
          clock: clock,
        );
        final cashboxRepo = CashboxRepositoryImpl(
          dao: CashboxDao(appDb),
          transactionRunner: txRunner,
          commitPendingDocumentUseCase: commitDoc,
          documentsRepository: docsRepo,
          clock: clock,
        );
        final salesRepo = SalesRepositoryImpl(
          dao: SalesDao(appDb),
          documentsRepository: docsRepo,
          clock: clock,
        );
        final reportsRepo = ReportsRepositoryImpl(ReportsDao(appDb));

        final createUnit = CreateUnitUseCase(unitsRepo, clock);
        final saveProduct = SaveProductUseCase(productsRepo, unitsRepo, clock);
        final createSale = CreateAndPostSaleUseCase(
          salesRepository: salesRepo,
          transactionRunner: txRunner,
          recordSaleDeductionUseCase: RecordSaleDeductionUseCase(
            inventoryRepo,
            clock,
          ),
          recordSaleCashEntryUseCase: RecordSaleCashEntryUseCase(
            cashboxRepo,
            clock,
          ),
          commitPendingDocumentUseCase: commitDoc,
          clock: clock,
        );
        final updateSale = UpdateSaleUseCase(
          salesRepository: salesRepo,
          transactionRunner: txRunner,
          updateSaleStockMovementUseCase: UpdateSaleStockMovementUseCase(
            inventoryRepo,
            clock,
          ),
          updateSaleCashEntryUseCase: UpdateSaleCashEntryUseCase(
            cashboxRepo,
            clock,
          ),
        );
        final reverseSale = ReverseSaleUseCase(
          salesRepository: salesRepo,
          transactionRunner: txRunner,
          reverseSaleStockMovementUseCase: ReverseSaleStockMovementUseCase(
            inventoryRepo,
          ),
          reverseSaleCashEntryUseCase: ReverseSaleCashEntryUseCase(cashboxRepo),
          clock: clock,
        );

        final piece = await createUnit('حبة');
        final chicken = await saveProduct(
          name: 'دجاج',
          productType: ProductType.saleable,
          unitId: piece.id,
          sellingPrice: const Money(4500),
        );
        final medium = await saveProduct(
          name: 'دجاج وسط',
          productType: ProductType.saleable,
          unitId: piece.id,
          sellingPrice: const Money(5000),
          parentProductId: chicken.id,
        );
        final large = await saveProduct(
          name: 'دجاج كبير',
          productType: ProductType.saleable,
          unitId: piece.id,
          sellingPrice: const Money(6000),
          parentProductId: chicken.id,
        );

        // Opening balance on parent succeeds; variants are rejected.
        await inventoryRepo.postOpeningBalance(
          productId: chicken.id,
          quantity: ScaledQuantity.fromInt(20),
          occurredAt: clock.now(),
        );
        await expectLater(
          inventoryRepo.postOpeningBalance(
            productId: medium.id,
            quantity: ScaledQuantity.fromInt(5),
            occurredAt: clock.now(),
          ),
          throwsA(isA<ValidationFailure>()),
        );
        await expectLater(
          inventoryRepo.postReceipt(
            lines: <StockMovementLineInput>[
              StockMovementLineInput(
                productId: medium.id,
                quantity: ScaledQuantity.fromInt(5),
              ),
            ],
            occurredAt: clock.now(),
            adoptZeroOpeningIfMissing: true,
          ),
          throwsA(isA<ValidationFailure>()),
        );

        // Stock summaries only list parent product `دجاج`.
        final summaries = await inventoryRepo.getStockSummaries();
        expect(summaries, hasLength(1));
        expect(summaries.single.productId, chicken.id);
        expect(summaries.single.currentBalance, ScaledQuantity.fromInt(20));

        // Selling variants deducts from parent `دجاج`.
        final sale = await createSale(
          occurredAt: clock.now(),
          adoptZeroOpeningIfMissing: true,
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: medium.id,
              quantity: ScaledQuantity.fromInt(3),
              unitPrice: const Money(5000),
            ),
            SaleLineInput(
              productId: medium.id,
              quantity: ScaledQuantity.fromInt(2),
              unitPrice: const Money(4000),
            ),
            SaleLineInput(
              productId: large.id,
              quantity: ScaledQuantity.fromInt(4),
              unitPrice: const Money(6000),
            ),
          ],
        );
        expect(
          await inventoryRepo.getProductBalance(chicken.id, warehouseId: 1),
          ScaledQuantity.fromInt(11),
        );

        // Issuing a variant also deducts from parent `دجاج`.
        await inventoryRepo.postIssue(
          lines: <StockMovementLineInput>[
            StockMovementLineInput(
              productId: medium.id,
              quantity: ScaledQuantity.fromInt(1),
            ),
          ],
          occurredAt: clock.now(),
        );
        expect(
          await inventoryRepo.getProductBalance(chicken.id, warehouseId: 1),
          ScaledQuantity.fromInt(10),
        );

        // Financial report groups description by (product, price) AND resolves
        // ending stock balance to parent `دجاج` (10), never fake 0 for variants.
        final finReport = await reportsRepo.getDailyFinancialReport(
          '2026-12-20',
          statsWarehouseId: 1,
        );
        final saleEntry = finReport.entries.firstWhere(
          (e) => e.saleId == sale.id,
        );
        expect(
          saleEntry.description,
          'دجاج وسط (3 حبة بسعر 5,000 ر.ي)، '
          'دجاج وسط (2 حبة بسعر 4,000 ر.ي)، '
          'دجاج كبير (4 حبة بسعر 6,000 ر.ي)',
        );
        expect(finReport.endingProductBalances, hasLength(1));
        expect(finReport.endingProductBalances.single.productId, chicken.id);
        expect(
          finReport.endingProductBalances.single.remainingBalance,
          ScaledQuantity.fromInt(10),
        );

        // Filtering Financial Report by parent product `دجاج` matches sales of
        // its variants (`دجاج وسط`, `دجاج كبير`) and returns parent balance (10).
        final filteredByParent = await reportsRepo.getDailyFinancialReport(
          '2026-12-20',
          productIds: <int>{chicken.id},
          statsWarehouseId: 1,
        );
        expect(filteredByParent.entries, hasLength(1));
        expect(filteredByParent.entries.single.saleId, sale.id);
        expect(filteredByParent.entries.single.saleLines, hasLength(3));
        expect(
          filteredByParent.endingProductBalances.single.productId,
          chicken.id,
        );
        expect(
          filteredByParent.endingProductBalances.single.remainingBalance,
          ScaledQuantity.fromInt(10),
        );

        // Editing the sale adjusts parent `دجاج` stock atomically.
        await updateSale(
          saleId: sale.id,
          occurredAt: clock.now(),
          warehouseId: 1,
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: medium.id,
              quantity: ScaledQuantity.fromInt(4),
              unitPrice: const Money(5000),
            ),
          ],
        );
        expect(
          await inventoryRepo.getProductBalance(chicken.id, warehouseId: 1),
          ScaledQuantity.fromInt(15),
        );

        // Reversing the sale restores parent `دجاج` stock.
        await reverseSale(saleId: sale.id);
        expect(
          await inventoryRepo.getProductBalance(chicken.id, warehouseId: 1),
          ScaledQuantity.fromInt(19),
        );
      } finally {
        await appDb.close();
      }
    });
  });
}
