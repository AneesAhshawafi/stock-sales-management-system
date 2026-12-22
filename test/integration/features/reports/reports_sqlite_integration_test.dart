import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/reports_providers.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_product_type_filter.dart';

class _TestRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TestRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory rootDir;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('reports_int_root_');
  });

  tearDown(() async {
    if (!rootDir.existsSync()) return;
    for (var attempt = 0; attempt < 20; attempt++) {
      try {
        rootDir.deleteSync(recursive: true);
        break;
      } on FileSystemException {
        if (attempt == 19) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    }
  });

  ProviderContainer createContainer() {
    return ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TestRootDirectoryProvider(rootDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
      ],
    );
  }

  test('DailyFinancialReport computes opening/closing balances, chronological balanceBefore/balanceAfter, saleLines & attachments', () async {
    final container = createContainer();
    addTearDown(container.dispose);

    final appDb = await container.read(appDatabaseProvider.future);
    final db = await appDb.database;

    // Seed unit, product, and user.
    final unitId = await db.insert(DbTables.units, <String, Object?>{
      'name': 'كيس',
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
    });
    final productId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'أرز بسمتي',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 5000,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });

    // Day 1 (2026-12-03): opening 20,000 + expense 3,000 => 17,000.
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'opening',
      'direction': 'in',
      'occurred_at': '2026-12-03T08:00:00.000',
      'amount_minor': 20000,
      'description': 'رصيد افتتاحي',
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-03T08:00:00.000',
    });
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'expense',
      'direction': 'out',
      'occurred_at': '2026-12-03T15:00:00.000',
      'amount_minor': 3000,
      'description': 'كهرباء',
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-03T15:00:00.000',
    });

    // Day 2 (2026-12-04):
    // 1) Sale at 09:00 for 10,000 (2 x 5,000)
    final saleId = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0001',
      'occurred_at': '2026-12-04T09:00:00.000',
      'created_by': 1,
      'status': 'posted',
      'total_minor': 10000,
      'created_at': '2026-12-04T09:00:00.000',
    });
    await db.insert(DbTables.saleLines, <String, Object?>{
      'sale_id': saleId,
      'product_id': productId,
      'quantity': 2000,
      'unit_price_minor': 5000,
      'line_total_minor': 10000,
    });
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'sale',
      'direction': 'in',
      'occurred_at': '2026-12-04T09:00:00.000',
      'amount_minor': 10000,
      'description': 'مبيعات فاتورة INV-20261204-0001',
      'sale_id': saleId,
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-04T09:00:00.000',
    });

    // 2) Bank deposit at 12:30 for 7,000 with document attachment
    final depositTxId = await db.insert(
      DbTables.cashTransactions,
      <String, Object?>{
        'transaction_type': 'bank_deposit',
        'direction': 'out',
        'occurred_at': '2026-12-04T12:30:00.000',
        'amount_minor': 7000,
        'description': 'إيداع بنكي',
        'created_by': 1,
        'status': 'posted',
        'created_at': '2026-12-04T12:30:00.000',
      },
    );
    await db.insert(DbTables.documents, <String, Object?>{
      'cash_transaction_id': depositTxId,
      'document_type': 'bank_deposit_slip',
      'file_path': 'documents/2026/12/deposit_slip.jpg',
      'created_at': '2026-12-04T12:30:00.000',
    });

    final useCase = await container.read(
      getDailyFinancialReportUseCaseProvider.future,
    );
    final report = await useCase(DateTime(2026, 12, 4));

    expect(report.date, '2026-12-04');
    expect(report.currency, 'YER');
    expect(report.openingDayBalance, const Money(17000));
    expect(report.closingBalance, const Money(20000));
    expect(report.entries.length, 2);

    // Entries are returned newest-first while preserving chronological balances.
    final newest = report.entries[0];
    expect(newest.transactionType, CashTransactionType.bankDeposit);
    expect(newest.direction, CashDirection.outDirection);
    expect(newest.balanceBefore, const Money(27000));
    expect(newest.balanceAfter, const Money(20000));
    expect(newest.attachmentRelativePath, 'documents/2026/12/deposit_slip.jpg');

    final older = report.entries[1];
    expect(older.transactionType, CashTransactionType.sale);
    expect(older.direction, CashDirection.inDirection);
    expect(older.balanceBefore, const Money(17000));
    expect(older.balanceAfter, const Money(27000));
    expect(older.invoiceNumber, 'INV-20261204-0001');
    expect(older.saleLines.length, 1);
    expect(older.saleLines.single.productName, 'أرز بسمتي');
    expect(older.saleLines.single.quantity, ScaledQuantity.fromInt(2));
  });

  test('DailyInventoryReport groups sale quantities per (productId, createdBy) while keeping receipts/issues unmerged', () async {
    final container = createContainer();
    addTearDown(container.dispose);

    final appDb = await container.read(appDatabaseProvider.future);
    final db = await appDb.database;

    final unitId = await db.insert(DbTables.units, <String, Object?>{
      'name': 'حبة',
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
    });
    final productId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'عصير مانجو',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 500,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });

    final userAhmedId = await db.insert(DbTables.users, <String, Object?>{
      'display_name': 'أحمد',
      'is_active': 1,
    });
    final userFatimaId = await db.insert(DbTables.users, <String, Object?>{
      'display_name': 'فاطمة',
      'is_active': 1,
    });

    // Two receipts on 2026-12-04 (must remain unmerged).
    final r1 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'receipt',
      'direction': 'in',
      'occurred_at': '2026-12-04T08:00:00.000',
      'description': 'توريد 1',
      'created_by': userAhmedId,
      'status': 'posted',
      'created_at': '2026-12-04T08:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': r1,
      'product_id': productId,
      'quantity': 10000,
    });
    await db.insert(DbTables.documents, <String, Object?>{
      'stock_movement_id': r1,
      'document_type': 'receipt_slip',
      'file_path': 'documents/2026/12/r1.jpg',
      'created_at': '2026-12-04T08:00:00.000',
    });

    final r2 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'receipt',
      'direction': 'in',
      'occurred_at': '2026-12-04T09:00:00.000',
      'description': 'توريد 2',
      'created_by': userAhmedId,
      'status': 'posted',
      'created_at': '2026-12-04T09:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': r2,
      'product_id': productId,
      'quantity': 5000,
    });

    // Two sales by أحمد (2 + 3 = 5) and one sale by فاطمة (4) on same product.
    final s1 = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0001',
      'occurred_at': '2026-12-04T10:00:00.000',
      'created_by': userAhmedId,
      'status': 'posted',
      'total_minor': 1000,
      'created_at': '2026-12-04T10:00:00.000',
    });
    final sm1 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'sale',
      'direction': 'out',
      'occurred_at': '2026-12-04T10:00:00.000',
      'sale_id': s1,
      'created_by': userAhmedId,
      'status': 'posted',
      'created_at': '2026-12-04T10:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': sm1,
      'product_id': productId,
      'quantity': 2000,
    });

    final s2 = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0002',
      'occurred_at': '2026-12-04T11:00:00.000',
      'created_by': userAhmedId,
      'status': 'posted',
      'total_minor': 1500,
      'created_at': '2026-12-04T11:00:00.000',
    });
    final sm2 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'sale',
      'direction': 'out',
      'occurred_at': '2026-12-04T11:00:00.000',
      'sale_id': s2,
      'created_by': userAhmedId,
      'status': 'posted',
      'created_at': '2026-12-04T11:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': sm2,
      'product_id': productId,
      'quantity': 3000,
    });

    final s3 = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0003',
      'occurred_at': '2026-12-04T12:00:00.000',
      'created_by': userFatimaId,
      'status': 'posted',
      'total_minor': 2000,
      'created_at': '2026-12-04T12:00:00.000',
    });
    final sm3 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'sale',
      'direction': 'out',
      'occurred_at': '2026-12-04T12:00:00.000',
      'sale_id': s3,
      'created_by': userFatimaId,
      'status': 'posted',
      'created_at': '2026-12-04T12:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': sm3,
      'product_id': productId,
      'quantity': 4000,
    });

    final useCase = await container.read(
      getDailyInventoryReportUseCaseProvider.future,
    );
    final report = await useCase(DateTime(2026, 12, 4));

    // 2 unmerged receipts + 2 aggregated sale rows (أحمد & فاطمة) = 4 rows,
    // ordered newest-first.
    expect(report.entries.length, 4);
    expect(report.entries[0].operatorName, 'فاطمة');
    expect(report.entries[1].operatorName, 'أحمد');
    expect(report.entries[1].movementType, StockMovementType.sale);

    final receipts = report.entries
        .where((e) => e.movementType == StockMovementType.receipt)
        .toList();
    expect(receipts.length, 2);
    expect(receipts[0].direction, MovementDirection.inDirection);
    expect(receipts[0].quantity, ScaledQuantity.fromInt(5));
    expect(receipts[1].quantity, ScaledQuantity.fromInt(10));
    expect(receipts[1].attachmentRelativePath, 'documents/2026/12/r1.jpg');

    final sales = report.entries
        .where((e) => e.movementType == StockMovementType.sale)
        .toList();
    expect(sales.length, 2);

    final ahmedSale = sales.firstWhere((e) => e.operatorName == 'أحمد');
    expect(ahmedSale.description, 'مبيعات (أحمد)');
    expect(ahmedSale.quantity, ScaledQuantity.fromInt(5));

    final fatimaSale = sales.firstWhere((e) => e.operatorName == 'فاطمة');
    expect(fatimaSale.description, 'مبيعات (فاطمة)');
    expect(fatimaSale.quantity, ScaledQuantity.fromInt(4));
  });

  test('supports date range, product filtering, warehouse transfer direction, multi-attachments, and time-accurate ending stock stats', () async {
    final container = createContainer();
    addTearDown(container.dispose);

    final appDb = await container.read(appDatabaseProvider.future);
    final db = await appDb.database;

    final unitId = await db.insert(DbTables.units, <String, Object?>{
      'name': 'كيس',
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
    });
    final sugarId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'سكر',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 3000,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });
    final teaId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'شاي',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 2000,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });
    // Unsold active main product in Branch to verify "الكل" includes all products.
    final oilId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'زيت طبخ',
      'product_type': 'saleable',
      'unit_id': unitId,
      'selling_price_minor': 4000,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });
    // Consumable main product in Branch to verify all/saleable/consumable filters.
    final bagsId = await db.insert(DbTables.products, <String, Object?>{
      'name': 'أكياس تغليف',
      'product_type': 'consumable',
      'unit_id': unitId,
      'selling_price_minor': null,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });

    final branchId = await db.insert(DbTables.warehouses, <String, Object?>{
      'name': 'فرع عدن',
      'is_default': 0,
      'is_active': 1,
      'created_at': '2026-12-01T08:00:00.000',
      'updated_at': '2026-12-01T08:00:00.000',
    });

    // Opening stock in Warehouse 1 (Dec 2): 20 sugar, 10 tea.
    final mOpen = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'opening',
      'direction': 'in',
      'warehouse_id': 1,
      'occurred_at': '2026-12-02T08:00:00.000',
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-02T08:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': mOpen,
      'product_id': sugarId,
      'quantity': 20000,
    });
    final mBranchOilOpen = await db.insert(
      DbTables.stockMovements,
      <String, Object?>{
        'movement_type': 'opening',
        'direction': 'in',
        'warehouse_id': branchId,
        'occurred_at': '2026-12-02T08:30:00.000',
        'created_by': 1,
        'status': 'posted',
        'created_at': '2026-12-02T08:30:00.000',
      },
    );
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': mBranchOilOpen,
      'product_id': oilId,
      'quantity': 15000,
    });
    final mBranchBagsReceipt = await db.insert(
      DbTables.stockMovements,
      <String, Object?>{
        'movement_type': 'receipt',
        'direction': 'in',
        'warehouse_id': branchId,
        'occurred_at': '2026-12-04T08:45:00.000',
        'description': 'توريد أكياس',
        'created_by': 1,
        'status': 'posted',
        'created_at': '2026-12-04T08:45:00.000',
      },
    );
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': mBranchBagsReceipt,
      'product_id': bagsId,
      'quantity': 30000,
    });

    // Transfer from Warehouse 1 -> Branch (Dec 4): 8 sugar.
    final mTransfer = await db.insert(
      DbTables.stockMovements,
      <String, Object?>{
        'movement_type': 'transfer',
        'direction': 'out',
        'warehouse_id': 1,
        'target_warehouse_id': branchId,
        'occurred_at': '2026-12-04T09:00:00.000',
        'created_by': 1,
        'status': 'posted',
        'created_at': '2026-12-04T09:00:00.000',
      },
    );
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': mTransfer,
      'product_id': sugarId,
      'quantity': 8000,
    });
    await db.insert(DbTables.documents, <String, Object?>{
      'stock_movement_id': mTransfer,
      'document_type': 'receipt_slip',
      'file_path': 'documents/2026/12/tr1.jpg',
      'created_at': '2026-12-04T09:00:00.000',
    });
    await db.insert(DbTables.documents, <String, Object?>{
      'stock_movement_id': mTransfer,
      'document_type': 'receipt_slip',
      'file_path': 'documents/2026/12/tr2.jpg',
      'created_at': '2026-12-04T09:00:00.000',
    });

    // Future receipt on Branch AFTER Dec 5 (on Dec 8): +50 sugar (must NOT affect Dec 4-5 ending stats).
    final mFuture = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'receipt',
      'direction': 'in',
      'warehouse_id': branchId,
      'occurred_at': '2026-12-08T10:00:00.000',
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-08T10:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': mFuture,
      'product_id': sugarId,
      'quantity': 50000,
    });

    // Cashbox + Sales:
    // Dec 2 opening cash: 1,000
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'opening',
      'direction': 'in',
      'occurred_at': '2026-12-02T08:00:00.000',
      'amount_minor': 1000,
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-02T08:00:00.000',
    });

    // Dec 4 sale from Branch: 2 sugar (6,000) + 1 tea (2,000) = 8,000
    final s1 = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0001',
      'warehouse_id': branchId,
      'occurred_at': '2026-12-04T11:00:00.000',
      'created_by': 1,
      'status': 'posted',
      'total_minor': 8000,
      'created_at': '2026-12-04T11:00:00.000',
    });
    await db.insert(DbTables.saleLines, <String, Object?>{
      'sale_id': s1,
      'product_id': sugarId,
      'quantity': 2000,
      'unit_price_minor': 3000,
      'line_total_minor': 6000,
    });
    await db.insert(DbTables.saleLines, <String, Object?>{
      'sale_id': s1,
      'product_id': teaId,
      'quantity': 1000,
      'unit_price_minor': 2000,
      'line_total_minor': 2000,
    });
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'sale',
      'direction': 'in',
      'occurred_at': '2026-12-04T11:00:00.000',
      'amount_minor': 8000,
      'description': 'مبيعات فاتورة INV-20261204-0001',
      'sale_id': s1,
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-04T11:00:00.000',
    });
    final ms1 = await db.insert(DbTables.stockMovements, <String, Object?>{
      'movement_type': 'sale',
      'direction': 'out',
      'warehouse_id': branchId,
      'occurred_at': '2026-12-04T11:00:00.000',
      'sale_id': s1,
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-04T11:00:00.000',
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': ms1,
      'product_id': sugarId,
      'quantity': 2000,
    });
    await db.insert(DbTables.stockMovementLines, <String, Object?>{
      'movement_id': ms1,
      'product_id': teaId,
      'quantity': 1000,
    });

    // Dec 5 expense: 500
    await db.insert(DbTables.cashTransactions, <String, Object?>{
      'transaction_type': 'expense',
      'direction': 'out',
      'occurred_at': '2026-12-05T14:00:00.000',
      'amount_minor': 500,
      'description': 'نقل',
      'created_by': 1,
      'status': 'posted',
      'created_at': '2026-12-05T14:00:00.000',
    });

    // 1) Financial report for Dec 4..5 with ending stats in Branch:
    final getFinancial = await container.read(
      getDailyFinancialReportUseCaseProvider.future,
    );
    final finRange = await getFinancial(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      statsWarehouseId: branchId,
    );
    expect(finRange.date, '2026-12-04');
    expect(finRange.toDate, '2026-12-05');
    expect(finRange.openingDayBalance, const Money(1000));
    expect(finRange.closingBalance, const Money(8500));
    expect(finRange.entries.length, 2);
    // Newest-first: Dec 5 expense first, Dec 4 sale second.
    expect(finRange.entries.first.transactionType, CashTransactionType.expense);
    expect(
      finRange.entries[1].description,
      'سكر (2 كيس بسعر 3,000 ر.ي)، شاي (1 كيس بسعر 2,000 ر.ي)',
    );

    // Unfiltered ("الكل") financial report returns ending balances for ALL
    // active main products in Branch (both saleable AND consumable).
    expect(
      finRange.endingProductBalances.map((b) => b.productId).toSet(),
      <int>{sugarId, teaId, oilId, bagsId},
    );
    final oilEndStats = finRange.endingProductBalances.firstWhere(
      (b) => b.productId == oilId,
    );
    expect(oilEndStats.remainingBalance, ScaledQuantity.fromInt(15));
    final bagsEndStats = finRange.endingProductBalances.firstWhere(
      (b) => b.productId == bagsId,
    );
    expect(bagsEndStats.remainingBalance, ScaledQuantity.fromInt(30));

    // Saleable-only financial report excludes consumables from ending balances.
    final finSaleableOnly = await getFinancial(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      productTypeFilter: ReportProductTypeFilter.saleableOnly,
      statsWarehouseId: branchId,
    );
    expect(
      finSaleableOnly.endingProductBalances.map((b) => b.productId).toSet(),
      <int>{sugarId, teaId, oilId},
    );

    // Consumable-only financial report shows only consumables in ending balances.
    final finConsumableOnly = await getFinancial(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      productTypeFilter: ReportProductTypeFilter.consumableOnly,
      statsWarehouseId: branchId,
    );
    expect(
      finConsumableOnly.endingProductBalances.map((b) => b.productId).toSet(),
      <int>{bagsId},
    );

    final sugarEndStats = finRange.endingProductBalances.firstWhere(
      (b) => b.productId == sugarId,
    );
    // Transfer +8 minus Dec 4 sale -2 = 6 (ignores Dec 8 receipt +50).
    expect(sugarEndStats.remainingBalance, ScaledQuantity.fromInt(6));

    // 2) Financial report filtered to sugar only:
    final finSugarOnly = await getFinancial(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      productIds: <int>{sugarId},
      statsWarehouseId: branchId,
    );
    expect(finSugarOnly.entries.length, 1);
    expect(finSugarOnly.entries.single.amount, const Money(6000));
    expect(
      finSugarOnly.entries.single.description,
      'سكر (2 كيس بسعر 3,000 ر.ي)',
    );
    expect(finSugarOnly.endingProductBalances.length, 1);
    expect(finSugarOnly.endingProductBalances.single.productId, sugarId);

    // 3) Inventory report scoped to Branch for sugar (Dec 4..5):
    final getInventory = await container.read(
      getDailyInventoryReportUseCaseProvider.future,
    );
    final invBranch = await getInventory(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      warehouseId: branchId,
      productIds: <int>{sugarId},
    );
    expect(invBranch.warehouseName, 'فرع عدن');
    expect(invBranch.entries.length, 2);

    final transferEntry = invBranch.entries.firstWhere(
      (e) => e.movementType == StockMovementType.transfer,
    );
    expect(transferEntry.direction, MovementDirection.inDirection);
    expect(transferEntry.description, contains('مع المستخدم الرئيسي'));
    expect(transferEntry.effectiveAttachmentPaths.length, 2);
    expect(
      invBranch.endingProductBalances.single.remainingBalance,
      ScaledQuantity.fromInt(6),
    );

    // 4) Inventory report productTypeFilter (all / saleableOnly / consumableOnly):
    final invAll = await getInventory(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      warehouseId: branchId,
    );
    expect(invAll.endingProductBalances.map((b) => b.productId).toSet(), <int>{
      sugarId,
      teaId,
      oilId,
      bagsId,
    });

    final invSaleableOnly = await getInventory(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      warehouseId: branchId,
      productTypeFilter: ReportProductTypeFilter.saleableOnly,
    );
    expect(
      invSaleableOnly.endingProductBalances.map((b) => b.productId).toSet(),
      <int>{sugarId, teaId, oilId},
    );
    expect(invSaleableOnly.entries.any((e) => e.productId == bagsId), isFalse);

    final invConsumableOnly = await getInventory(
      DateTime(2026, 12, 4),
      toDate: DateTime(2026, 12, 5),
      warehouseId: branchId,
      productTypeFilter: ReportProductTypeFilter.consumableOnly,
    );
    expect(
      invConsumableOnly.endingProductBalances.map((b) => b.productId).toSet(),
      <int>{bagsId},
    );
    expect(invConsumableOnly.entries, hasLength(1));
    expect(invConsumableOnly.entries.single.productId, bagsId);
  });
}
