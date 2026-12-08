import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_ledger_entry.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line_input.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_filter.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line_input.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_status.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/create_and_post_sale_usecase.dart';

class _TestRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TestRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _FailingCashboxRepository implements CashboxRepository {
  @override
  Future<CashLedgerEntry> recordSaleCashEntry({
    required int saleId,
    required Money amount,
    required DateTime occurredAt,
    required String description,
    int? createdByUserId,
    bool adoptZeroOpeningIfMissing = false,
    TransactionContext? tx,
  }) async {
    throw const TransactionAbortedFailure();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _makeJpeg() {
  final image = img.Image(width: 24, height: 24, numChannels: 3);
  for (final pixel in image) {
    pixel
      ..r = 30
      ..g = 100
      ..b = 200;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

List<File> _listPermanentDocuments(AppPaths paths) {
  final dir = Directory(paths.documentsDirectoryPath);
  if (!dir.existsSync()) return const <File>[];
  return dir.listSync(recursive: true).whereType<File>().toList();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory rootDir;
  late Directory tempDir;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('sales_int_root_');
    tempDir = Directory.systemTemp.createTempSync('sales_int_tmp_');
  });

  tearDown(() async {
    for (final dir in <Directory>[rootDir, tempDir]) {
      if (!dir.existsSync()) continue;
      for (var attempt = 0; attempt < 20; attempt++) {
        try {
          dir.deleteSync(recursive: true);
          break;
        } on FileSystemException {
          if (attempt == 19) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }
    }
  });

  ProviderContainer createContainer({DateTime? fixedNow}) {
    return ProviderContainer(
      overrides: [
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        appRootDirectoryProvider.overrideWithValue(
          _TestRootDirectoryProvider(rootDir),
        ),
        documentTempDirectoryProvider.overrideWithValue(
          FixedTempDirectoryProvider(tempDir),
        ),
        if (fixedNow != null)
          clockProvider.overrideWithValue(_FixedClock(fixedNow)),
      ],
    );
  }

  Future<({int saleableId, int consumableId})> seedCatalogAndOpening(
    ProviderContainer container, {
    required DateTime now,
    ScaledQuantity openingStock = const ScaledQuantity(5000),
    Money? cashOpening = const Money(10000),
  }) async {
    final createUnit = await container.read(createUnitUseCaseProvider.future);
    final unit = await createUnit('قطعة');

    final saveProduct = await container.read(saveProductUseCaseProvider.future);
    final saleable = await saveProduct(
      name: 'شاي أخضر',
      productType: ProductType.saleable,
      unitId: unit.id,
      sellingPrice: const Money(2500),
    );
    final consumable = await saveProduct(
      name: 'أكياس تغليف',
      productType: ProductType.consumable,
      unitId: unit.id,
    );

    final postStockOpening = await container.read(
      postOpeningBalanceUseCaseProvider.future,
    );
    await postStockOpening(
      productId: saleable.id,
      quantity: openingStock,
      occurredAt: now,
    );

    if (cashOpening != null) {
      final postCashOpening = await container.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      await postCashOpening(amount: cashOpening, occurredAt: now);
    }

    return (saleableId: saleable.id, consumableId: consumable.id);
  }

  test('selling last remaining stock unit reduces stock to 0 and increases cashbox', () async {
    final now = DateTime(2026, 12, 4, 10, 0);
    final container = createContainer(fixedNow: now);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(
      container,
      now: now,
      openingStock: ScaledQuantity.fromInt(3),
      cashOpening: const Money(10000),
    );

    final createSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );
    final sale = await createSale(
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(3),
          unitPrice: const Money(2500),
        ),
      ],
    );

    expect(sale.invoiceNumber, 'INV-20261204-0001');
    expect(sale.total, const Money(7500));
    expect(sale.status, SaleStatus.posted);

    final getBalance = await container.read(
      getProductBalanceUseCaseProvider.future,
    );
    expect(await getBalance(seeded.saleableId), ScaledQuantity.zero);

    final getCashBalance = await container.read(
      getCurrentCashBalanceUseCaseProvider.future,
    );
    expect(await getCashBalance(), const Money(17500));
  });

  test(
    'overselling throws InsufficientStockFailure and leaves zero DB changes',
    () async {
      final now = DateTime(2026, 12, 4, 10, 0);
      final container = createContainer(fixedNow: now);
      addTearDown(container.dispose);

      final seeded = await seedCatalogAndOpening(
        container,
        now: now,
        openingStock: ScaledQuantity.fromInt(2),
        cashOpening: const Money(5000),
      );

      final createSale = await container.read(
        createAndPostSaleUseCaseProvider.future,
      );

      await expectLater(
        () => createSale(
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: seeded.saleableId,
              quantity: ScaledQuantity.fromInt(3),
              unitPrice: const Money(2500),
            ),
          ],
        ),
        throwsA(
          isA<InsufficientStockFailure>().having(
            (f) => f.message,
            'message',
            AppErrorMessages.insufficientStock,
          ),
        ),
      );

      final appDb = await container.read(appDatabaseProvider.future);
      final db = await appDb.database;
      expect(await db.query(DbTables.sales), isEmpty);
      expect(await db.query(DbTables.saleLines), isEmpty);
      // Only the 1 opening stock movement & 1 opening cash transaction exist.
      expect((await db.query(DbTables.stockMovements)).length, 1);
      expect((await db.query(DbTables.cashTransactions)).length, 1);
    },
  );

  test(
    'selling a consumable product throws ConsumableNotSaleableFailure',
    () async {
      final now = DateTime(2026, 12, 4, 10, 0);
      final container = createContainer(fixedNow: now);
      addTearDown(container.dispose);

      final seeded = await seedCatalogAndOpening(container, now: now);
      final createSale = await container.read(
        createAndPostSaleUseCaseProvider.future,
      );

      await expectLater(
        () => createSale(
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: seeded.consumableId,
              quantity: ScaledQuantity.one,
              unitPrice: const Money(1000),
            ),
          ],
        ),
        throwsA(isA<ConsumableNotSaleableFailure>()),
      );

      final appDb = await container.read(appDatabaseProvider.future);
      final db = await appDb.database;
      expect(await db.query(DbTables.sales), isEmpty);
    },
  );

  test('partial failure after sales and stock inserts rolls back all tables and documents', () async {
    final now = DateTime(2026, 12, 4, 10, 0);
    final container = createContainer(fixedNow: now);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(
      container,
      now: now,
      openingStock: ScaledQuantity.fromInt(5),
    );

    final tempFile = File(p.join(tempDir.path, 'staged_sale.jpg'));
    tempFile.writeAsBytesSync(_makeJpeg());

    final failingUseCase = CreateAndPostSaleUseCase(
      salesRepository: await container.read(salesRepositoryProvider.future),
      transactionRunner: await container.read(transactionRunnerProvider.future),
      recordSaleDeductionUseCase: await container.read(
        recordSaleDeductionUseCaseProvider.future,
      ),
      recordSaleCashEntryUseCase: RecordSaleCashEntryUseCase(
        _FailingCashboxRepository(),
        _FixedClock(now),
      ),
      commitPendingDocumentUseCase: await container.read(
        commitPendingDocumentUseCaseProvider.future,
      ),
      clock: _FixedClock(now),
    );

    await expectLater(
      () => failingUseCase(
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: seeded.saleableId,
            quantity: ScaledQuantity.fromInt(2),
            unitPrice: const Money(2500),
          ),
        ],
        documentDraft: PendingDocumentDraft(
          tempFilePath: tempFile.path,
          documentType: DocumentType.saleDocument,
        ),
      ),
      throwsA(isA<TransactionAbortedFailure>()),
    );

    final appDb = await container.read(appDatabaseProvider.future);
    final db = await appDb.database;
    expect(await db.query(DbTables.sales), isEmpty);
    expect(await db.query(DbTables.saleLines), isEmpty);
    expect((await db.query(DbTables.stockMovements)).length, 1);
    expect((await db.query(DbTables.cashTransactions)).length, 1);
    expect(await db.query(DbTables.documents), isEmpty);

    final paths = await container.read(appPathsProvider.future);
    expect(_listPermanentDocuments(paths), isEmpty);
  });

  test('updating product selling price after sale preserves historical unit_price_minor', () async {
    final now = DateTime(2026, 12, 4, 10, 0);
    final container = createContainer(fixedNow: now);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(container, now: now);
    final createSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );
    final sale = await createSale(
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(2),
          unitPrice: const Money(2500),
        ),
      ],
    );

    // Update catalog price to 4,000 YER
    final getProductById = await container.read(
      getProductByIdUseCaseProvider.future,
    );
    final product = (await getProductById(seeded.saleableId))!;
    final saveProduct = await container.read(saveProductUseCaseProvider.future);
    await saveProduct(
      id: product.id,
      name: product.name,
      productType: product.productType,
      unitId: product.unitId,
      sellingPrice: const Money(4000),
    );

    final getSaleDetails = await container.read(
      getSaleDetailsUseCaseProvider.future,
    );
    final details = await getSaleDetails(sale.id);
    expect(details.lines.single.unitPrice, const Money(2500));
    expect(details.lines.single.lineTotal, const Money(5000));
    expect(details.sale.total, const Money(5000));
  });

  test('sequential INV-YYYYMMDD-0001/0002 numbering, document commit, and ReverseSaleUseCase', () async {
    final now = DateTime(2026, 12, 4, 14, 15);
    final container = createContainer(fixedNow: now);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(
      container,
      now: now,
      openingStock: ScaledQuantity.fromInt(10),
      cashOpening: const Money(10000),
    );

    final tempFile = File(p.join(tempDir.path, 'sale_doc.jpg'));
    tempFile.writeAsBytesSync(_makeJpeg());

    final createSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );

    final sale1 = await createSale(
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(2),
          unitPrice: const Money(2000),
        ),
      ],
      documentDraft: PendingDocumentDraft(
        tempFilePath: tempFile.path,
        documentType: DocumentType.saleDocument,
      ),
    );

    final sale2 = await createSale(
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(3),
          unitPrice: const Money(2000),
        ),
      ],
    );

    expect(sale1.invoiceNumber, 'INV-20261204-0001');
    expect(sale2.invoiceNumber, 'INV-20261204-0002');

    final getSaleDetails = await container.read(
      getSaleDetailsUseCaseProvider.future,
    );
    final details1 = await getSaleDetails(sale1.id);
    expect(details1.attachment, isNotNull);
    expect(details1.createdByDisplayName, isNotEmpty);

    final getSales = await container.read(getSalesUseCaseProvider.future);
    final filtered = await getSales(
      filter: const SaleFilter(searchQuery: '0002'),
    );
    expect(filtered.map((s) => s.id), <int>[sale2.id]);

    // Reverse sale1
    final reverseSale = await container.read(reverseSaleUseCaseProvider.future);
    final reversed = await reverseSale(saleId: sale1.id, reason: 'إرجاع');
    expect(reversed.status, SaleStatus.reversed);

    // Stock: 10 - 2 - 3 + 2 = 7
    final getBalance = await container.read(
      getProductBalanceUseCaseProvider.future,
    );
    expect(await getBalance(seeded.saleableId), ScaledQuantity.fromInt(7));

    // Cash: 10000 + 4000 + 6000 - 4000 = 16000
    final getCashBalance = await container.read(
      getCurrentCashBalanceUseCaseProvider.future,
    );
    expect(await getCashBalance(), const Money(16000));

    // Double reversal rejected
    await expectLater(
      () => reverseSale(saleId: sale1.id),
      throwsA(isA<AlreadyReversedFailure>()),
    );
  });

  test('sales resolve configured sales_warehouse_id and store multiple attachments', () async {
    final now = DateTime(2026, 12, 4, 10, 0);
    final container = createContainer(fixedNow: now);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(
      container,
      now: now,
      openingStock: ScaledQuantity.fromInt(15),
      cashOpening: const Money(5000),
    );

    final createWarehouse = await container.read(
      createWarehouseUseCaseProvider.future,
    );
    final branchWarehouse = await createWarehouse('فرع عدن');

    final setSalesWarehouse = await container.read(
      setSalesWarehouseUseCaseProvider.future,
    );
    await setSalesWarehouse(branchWarehouse.id);

    final postReceipt = await container.read(postReceiptUseCaseProvider.future);
    await postReceipt(
      warehouseId: branchWarehouse.id,
      lines: <StockMovementLineInput>[
        StockMovementLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(8),
        ),
      ],
      occurredAt: now,
      adoptZeroOpeningIfMissing: true,
    );

    final temp1 = File(p.join(tempDir.path, 'sale_multi_1.jpg'))
      ..writeAsBytesSync(_makeJpeg());
    final temp2 = File(p.join(tempDir.path, 'sale_multi_2.jpg'))
      ..writeAsBytesSync(_makeJpeg());

    final createSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );
    final sale = await createSale(
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(3),
          unitPrice: const Money(2500),
        ),
      ],
      documentDrafts: <PendingDocumentDraft>[
        PendingDocumentDraft(
          tempFilePath: temp1.path,
          documentType: DocumentType.saleDocument,
          originalFileName: 'inv1.jpg',
        ),
        PendingDocumentDraft(
          tempFilePath: temp2.path,
          documentType: DocumentType.saleDocument,
          originalFileName: 'inv2.jpg',
        ),
      ],
    );

    expect(sale.warehouseId, branchWarehouse.id);
    expect(sale.warehouseName, 'فرع عدن');

    final getBalance = await container.read(
      getProductBalanceUseCaseProvider.future,
    );
    // Branch deducted (8 - 3 = 5), Main warehouse untouched (15)
    expect(
      await getBalance(seeded.saleableId, warehouseId: branchWarehouse.id),
      ScaledQuantity.fromInt(5),
    );
    expect(
      await getBalance(seeded.saleableId, warehouseId: 1),
      ScaledQuantity.fromInt(15),
    );

    final getDetails = await container.read(
      getSaleDetailsUseCaseProvider.future,
    );
    final details = await getDetails(sale.id);
    expect(details.warehouseName, 'فرع عدن');
    expect(details.effectiveAttachments.length, 2);
  });

  test('UpdateSaleUseCase edits sale, stock, cashbox, and files atomically with timeline guard', () async {
    final day1 = DateTime(2026, 12, 4, 10, 0);
    final day2 = DateTime(2026, 12, 5, 10, 0);
    final container = createContainer(fixedNow: day1);
    addTearDown(container.dispose);

    final seeded = await seedCatalogAndOpening(
      container,
      now: day1,
      openingStock: ScaledQuantity.fromInt(10),
      cashOpening: Money.zero,
    );

    final temp1 = File(p.join(tempDir.path, 'orig_1.jpg'))
      ..writeAsBytesSync(_makeJpeg());
    final temp2 = File(p.join(tempDir.path, 'orig_2.jpg'))
      ..writeAsBytesSync(_makeJpeg());
    final temp3 = File(p.join(tempDir.path, 'added_3.jpg'))
      ..writeAsBytesSync(_makeJpeg());

    final createSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );
    final sale = await createSale(
      occurredAt: day1,
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(2),
          unitPrice: const Money(3000),
        ),
      ],
      documentDrafts: <PendingDocumentDraft>[
        PendingDocumentDraft(
          tempFilePath: temp1.path,
          documentType: DocumentType.saleDocument,
        ),
        PendingDocumentDraft(
          tempFilePath: temp2.path,
          documentType: DocumentType.saleDocument,
        ),
      ],
    );

    // Post an expense of 5,000 on day2 relying on day1's 6,000 sale inflow.
    final postExpense = await container.read(
      postCashExpenseUseCaseProvider.future,
    );
    await postExpense(
      amount: const Money(5000),
      occurredAt: day2,
      description: 'مصروف تشغيلي',
      adoptZeroOpeningIfMissing: false,
    );

    final updateSale = await container.read(updateSaleUseCaseProvider.future);
    final getDetails = await container.read(
      getSaleDetailsUseCaseProvider.future,
    );
    final initialDetails = await getDetails(sale.id);
    final firstDocId = initialDetails.effectiveAttachments.first.id;
    final firstDocPath = initialDetails.effectiveAttachments.first.relativePath;

    // 1) Shrinking sale total to 3,000 violates day2's 5,000 expense -> rolls back.
    await expectLater(
      () => updateSale(
        saleId: sale.id,
        occurredAt: day1,
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: seeded.saleableId,
            quantity: ScaledQuantity.fromInt(1),
            unitPrice: const Money(3000),
          ),
        ],
      ),
      throwsA(isA<InsufficientCashFailure>()),
    );

    final getBalance = await container.read(
      getProductBalanceUseCaseProvider.future,
    );
    expect(await getBalance(seeded.saleableId), ScaledQuantity.fromInt(8));

    // 2) Overselling stock during edit (available = 8 + 2 = 10; asking 11) -> rolls back.
    await expectLater(
      () => updateSale(
        saleId: sale.id,
        occurredAt: day1,
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: seeded.saleableId,
            quantity: ScaledQuantity.fromInt(11),
            unitPrice: const Money(3000),
          ),
        ],
      ),
      throwsA(isA<InsufficientStockFailure>()),
    );

    // 3) Valid edit: increase qty to 3 (total 9,000), remove doc1, add doc3.
    final updated = await updateSale(
      saleId: sale.id,
      occurredAt: day1,
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(3),
          unitPrice: const Money(3000),
        ),
      ],
      addedDocuments: <PendingDocumentDraft>[
        PendingDocumentDraft(
          tempFilePath: temp3.path,
          documentType: DocumentType.saleDocument,
        ),
      ],
      removedDocumentIds: <int>[firstDocId],
    );

    expect(updated.total, const Money(9000));
    expect(await getBalance(seeded.saleableId), ScaledQuantity.fromInt(7));

    final getCashBalance = await container.read(
      getCurrentCashBalanceUseCaseProvider.future,
    );
    // 0 opening + 9000 edited sale - 5000 expense = 4000
    expect(await getCashBalance(), const Money(4000));

    final afterDetails = await getDetails(sale.id);
    expect(afterDetails.effectiveAttachments.length, 2);
    expect(
      afterDetails.effectiveAttachments.any((a) => a.id == firstDocId),
      isFalse,
    );

    final paths = await container.read(appPathsProvider.future);
    final deletedAbs = File(paths.resolveRelativeDocumentPath(firstDocPath));
    expect(deletedAbs.existsSync(), isFalse);
  });
}
