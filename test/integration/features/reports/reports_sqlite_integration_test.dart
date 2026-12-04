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

    final first = report.entries[0];
    expect(first.transactionType, CashTransactionType.sale);
    expect(first.direction, CashDirection.inDirection);
    expect(first.balanceBefore, const Money(17000));
    expect(first.balanceAfter, const Money(27000));
    expect(first.invoiceNumber, 'INV-20261204-0001');
    expect(first.saleLines.length, 1);
    expect(first.saleLines.single.productName, 'أرز بسمتي');
    expect(first.saleLines.single.quantity, ScaledQuantity.fromInt(2));

    final second = report.entries[1];
    expect(second.transactionType, CashTransactionType.bankDeposit);
    expect(second.direction, CashDirection.outDirection);
    expect(second.balanceBefore, const Money(27000));
    expect(second.balanceAfter, const Money(20000));
    expect(second.attachmentRelativePath, 'documents/2026/12/deposit_slip.jpg');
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

    // 2 unmerged receipts + 2 aggregated sale rows (أحمد & فاطمة) = 4 rows.
    expect(report.entries.length, 4);

    final receipts = report.entries
        .where((e) => e.movementType == StockMovementType.receipt)
        .toList();
    expect(receipts.length, 2);
    expect(receipts[0].direction, MovementDirection.inDirection);
    expect(receipts[0].quantity, ScaledQuantity.fromInt(10));
    expect(receipts[0].attachmentRelativePath, 'documents/2026/12/r1.jpg');
    expect(receipts[1].quantity, ScaledQuantity.fromInt(5));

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
}
