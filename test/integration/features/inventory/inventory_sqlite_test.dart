import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/documents/data/datasources/documents_dao.dart';
import 'package:stock_sales_management_system/features/documents/data/repositories/documents_repository_impl.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/local_document_storage.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/data/datasources/inventory_dao.dart';
import 'package:stock_sales_management_system/features/inventory/data/repositories/inventory_repository_impl.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/ledger_status.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line_input.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';

class _TestRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TestRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

class _FixedClock implements Clock {
  _FixedClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}

Uint8List _makeTestJpegBytes() {
  final image = img.Image(width: 24, height: 24, numChannels: 3);
  for (final pxl in image) {
    pxl
      ..r = 25
      ..g = 120
      ..b = 210;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

List<File> _listPermanentDocumentFiles(AppPaths paths) {
  final dir = Directory(paths.documentsDirectoryPath);
  if (!dir.existsSync()) return const <File>[];
  return dir.listSync(recursive: true).whereType<File>().toList();
}

Future<({int unitId, int saleableId, int consumableId})> _seedProducts(
  AppDatabase appDb,
) async {
  final db = await appDb.database;
  const now = '2026-12-04T09:00:00.000';
  final unitId = await db.insert(DbTables.units, <String, Object?>{
    'name': 'كيس',
    'is_active': 1,
    'created_at': now,
  });
  final saleableId = await db.insert(DbTables.products, <String, Object?>{
    'name': 'سكر أبيض',
    'product_type': 'saleable',
    'unit_id': unitId,
    'selling_price_minor': 1500,
    'low_stock_threshold': 5000, // 5.000
    'is_active': 1,
    'created_at': now,
    'updated_at': now,
  });
  final consumableId = await db.insert(DbTables.products, <String, Object?>{
    'name': 'أكياس تغليف',
    'product_type': 'consumable',
    'unit_id': unitId,
    'selling_price_minor': null,
    'low_stock_threshold': 2000, // 2.000
    'is_active': 1,
    'created_at': now,
    'updated_at': now,
  });
  return (unitId: unitId, saleableId: saleableId, consumableId: consumableId);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory rootDir;
  late Directory tempDir;
  late _FixedClock clock;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('inv_int_root_');
    tempDir = Directory.systemTemp.createTempSync('inv_int_tmp_');
    clock = _FixedClock(DateTime(2026, 12, 4, 10, 0));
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

  ProviderContainer createContainer() {
    return ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TestRootDirectoryProvider(rootDir),
        ),
        documentTempDirectoryProvider.overrideWithValue(
          FixedTempDirectoryProvider(tempDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        clockProvider.overrideWithValue(clock),
      ],
    );
  }

  group('InventoryRepository & SQLite FFI integration', () {
    test('enforces single opening balance per product and allows zero or positive opening', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final postOpening = await container.read(
        postOpeningBalanceUseCaseProvider.future,
      );
      final hasOpening = await container.read(
        hasOpeningBalanceUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getProductBalanceUseCaseProvider.future,
      );

      expect(await hasOpening(seeded.saleableId), isFalse);

      final opening = await postOpening(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.parseDecimal('10.5'),
        description: 'رصيد بداية المدة',
      );
      expect(opening.movementType, StockMovementType.opening);
      expect(opening.direction, MovementDirection.inDirection);
      expect(await hasOpening(seeded.saleableId), isTrue);
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(10500));

      // Second opening for the same product is rejected.
      await expectLater(
        postOpening(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(5),
        ),
        throwsA(
          isA<DuplicateOpeningBalanceFailure>().having(
            (e) => e.target,
            'target',
            OpeningBalanceTarget.product,
          ),
        ),
      );

      // Consumable product allows 0 opening balance.
      await postOpening(
        productId: seeded.consumableId,
        quantity: ScaledQuantity.zero,
      );
      expect(await hasOpening(seeded.consumableId), isTrue);
      expect(await getBalance(seeded.consumableId), ScaledQuantity.zero);
    });

    test('zero-adoption prompt & atomic 0-opening + receipt creation blocks later manual opening', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final postReceipt = await container.read(
        postReceiptUseCaseProvider.future,
      );
      final postOpening = await container.read(
        postOpeningBalanceUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getProductBalanceUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getStockLedgerUseCaseProvider.future,
      );

      // First receipt without opening and adoptZeroOpeningIfMissing=false -> prompt failure.
      await expectLater(
        postReceipt(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(8),
          adoptZeroOpeningIfMissing: false,
        ),
        throwsA(
          isA<ZeroOpeningConfirmationRequiredFailure>()
              .having((e) => e.target, 'target', OpeningBalanceTarget.product)
              .having((e) => e.productId, 'productId', seeded.saleableId)
              .having((e) => e.productName, 'productName', 'سكر أبيض'),
        ),
      );
      expect(await getLedger(productId: seeded.saleableId), isEmpty);

      // Resubmit with adoptZeroOpeningIfMissing=true -> atomically creates 0-opening + receipt.
      final receipt = await postReceipt(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.fromInt(8),
        adoptZeroOpeningIfMissing: true,
        description: 'توريد أولي',
      );
      expect(receipt.movementType, StockMovementType.receipt);
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(8000));

      final ledger = await getLedger(productId: seeded.saleableId);
      expect(ledger, hasLength(2));
      expect(
        ledger.map((e) => e.movementType),
        containsAll(<StockMovementType>[
          StockMovementType.opening,
          StockMovementType.receipt,
        ]),
      );

      // Subsequent manual opening balance fails with DuplicateOpeningBalanceFailure.
      await expectLater(
        postOpening(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(3),
        ),
        throwsA(isA<DuplicateOpeningBalanceFailure>()),
      );
    });

    test('issue > available is rejected with canonical Arabic error and preserves balance', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final postOpening = await container.read(
        postOpeningBalanceUseCaseProvider.future,
      );
      final postIssue = await container.read(postIssueUseCaseProvider.future);
      final getBalance = await container.read(
        getProductBalanceUseCaseProvider.future,
      );
      final getSummaries = await container.read(
        getStockSummariesUseCaseProvider.future,
      );

      await postOpening(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.parseDecimal('6.5'),
      );

      await expectLater(
        postIssue(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.parseDecimal('6.501'),
        ),
        throwsA(
          isA<InsufficientStockFailure>().having(
            (e) => e.message,
            'message',
            'الكمية المطلوبة أكبر من الرصيد المتاح.',
          ),
        ),
      );
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(6500));

      await postIssue(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.parseDecimal('2.375'),
      );
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(4125));

      // Balance 4.125 <= low_stock_threshold 5.000 -> isLowStock = true.
      final summaries = await getSummaries(searchQuery: 'سكر');
      expect(summaries, hasLength(1));
      expect(summaries.single.isLowStock, isTrue);
      expect(summaries.single.currentBalance, const ScaledQuantity(4125));
    });

    test('commits receipt document atomically and rolls back DB + storage on failure', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final paths = await container.read(appPathsProvider.future);
      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final stage = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );
      final postReceipt = await container.read(
        postReceiptUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getStockLedgerUseCaseProvider.future,
      );

      final draft = await stage(
        bytes: _makeTestJpegBytes(),
        documentType: DocumentType.receiptSlip,
        originalFileName: 'slip_1.jpg',
      );

      final receipt = await postReceipt(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.fromInt(4),
        documentDraft: draft,
        adoptZeroOpeningIfMissing: true,
      );

      expect(_listPermanentDocumentFiles(paths), hasLength(1));
      final entries = await getLedger(productId: seeded.saleableId);
      final receiptEntry = entries.firstWhere((e) => e.id == receipt.id);
      expect(receiptEntry.attachment, isNotNull);
      expect(receiptEntry.attachment!.documentType, DocumentType.receiptSlip);
      expect(receiptEntry.createdByDisplayName, 'المستخدم الرئيسي');

      // Now test rollback when committing a failing draft on consumableId (no opening yet).
      final missingDraft = PendingDocumentDraft(
        tempFilePath: '${tempDir.path}/does_not_exist.jpg',
        documentType: DocumentType.receiptSlip,
      );
      await expectLater(
        postReceipt(
          productId: seeded.consumableId,
          quantity: ScaledQuantity.fromInt(3),
          documentDraft: missingDraft,
          adoptZeroOpeningIfMissing: true,
        ),
        throwsA(isA<DocumentStorageFailure>()),
      );

      // Neither the auto-zero opening nor the receipt was committed!
      expect(await getLedger(productId: seeded.consumableId), isEmpty);
      expect(_listPermanentDocumentFiles(paths), hasLength(1));
    });

    test('rolls back DB when document storage throws mid-commit', () async {
      final paths = AppPaths.fromDirectory(rootDir);
      final appDb = AppDatabase(
        databaseFactory: databaseFactoryFfi,
        databasePath: paths.databaseFilePath,
      );
      await appDb.open();
      addTearDown(appDb.close);
      final seeded = await _seedProducts(appDb);

      final txRunner = SqliteTransactionRunner(appDb);
      final innerStorage = LocalDocumentStorage(
        appPaths: paths,
        tempDirectoryProvider: FixedTempDirectoryProvider(tempDir),
        clock: clock,
      );
      final failingRepo = DocumentsRepositoryImpl(
        dao: DocumentsDao(appDb),
        storage: _FailOnCommitStorage(innerStorage),
        transactionRunner: txRunner,
        clock: clock,
      );
      final invRepo = InventoryRepositoryImpl(
        dao: InventoryDao(appDb),
        transactionRunner: txRunner,
        commitPendingDocumentUseCase: CommitPendingDocumentUseCase(failingRepo),
        documentsRepository: failingRepo,
        clock: clock,
      );

      final staged = await innerStorage.stageTempDocument(
        bytes: _makeTestJpegBytes(),
      );
      await expectLater(
        invRepo.postReceipt(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(5),
          occurredAt: clock.now(),
          documentDraft: PendingDocumentDraft(
            tempFilePath: staged,
            documentType: DocumentType.receiptSlip,
          ),
          adoptZeroOpeningIfMissing: true,
        ),
        throwsA(isA<DocumentStorageFailure>()),
      );

      final db = await appDb.database;
      expect(await db.query(DbTables.stockMovements), isEmpty);
      expect(await db.query(DbTables.stockMovementLines), isEmpty);
      expect(await db.query(DbTables.documents), isEmpty);
      expect(_listPermanentDocumentFiles(paths), isEmpty);
    });

    test('enforces app_settings.require_receipt_document = true', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final db = await appDb.database;
      await db.update(
        DbTables.appSettings,
        <String, Object?>{'value': 'true'},
        where: 'key = ?',
        whereArgs: <Object?>[AppSettingKeys.requireReceiptDocument],
      );

      final isRequired = await container.read(
        isReceiptDocumentRequiredUseCaseProvider.future,
      );
      final postReceipt = await container.read(
        postReceiptUseCaseProvider.future,
      );
      final stage = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );

      expect(await isRequired(), isTrue);

      await expectLater(
        postReceipt(
          productId: seeded.saleableId,
          quantity: ScaledQuantity.fromInt(5),
          documentDraft: null,
          adoptZeroOpeningIfMissing: true,
        ),
        throwsA(
          isA<ValidationFailure>().having(
            (e) => e.code,
            'code',
            'receipt_document_required',
          ),
        ),
      );

      final draft = await stage(
        bytes: _makeTestJpegBytes(),
        documentType: DocumentType.receiptSlip,
      );
      final posted = await postReceipt(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.fromInt(5),
        documentDraft: draft,
        adoptZeroOpeningIfMissing: true,
      );
      expect(posted.movementType, StockMovementType.receipt);
    });

    test('sale deduction and reversal maintain exact derived balances and block negative reversals', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final seeded = await _seedProducts(appDb);
      final txRunner = await container.read(transactionRunnerProvider.future);
      final postOpening = await container.read(
        postOpeningBalanceUseCaseProvider.future,
      );
      final postReceipt = await container.read(
        postReceiptUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getProductBalanceUseCaseProvider.future,
      );
      final recordSale = await container.read(
        recordSaleDeductionUseCaseProvider.future,
      );
      final reverseSale = await container.read(
        reverseSaleStockMovementUseCaseProvider.future,
      );
      final reverseMovement = await container.read(
        reverseStockMovementUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getStockLedgerUseCaseProvider.future,
      );

      final opening = await postOpening(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.fromInt(10),
      );
      final receipt = await postReceipt(
        productId: seeded.saleableId,
        quantity: ScaledQuantity.fromInt(5),
      );
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(15000));

      // Create a posted sale row in DB to satisfy FK.
      final db = await appDb.database;
      final saleId = await db.insert(DbTables.sales, <String, Object?>{
        'invoice_number': 'INV-20261204-0001',
        'occurred_at': '2026-12-04T11:00:00.000',
        'created_by': 1,
        'status': 'posted',
        'total_minor': 6000,
        'created_at': '2026-12-04T11:00:00.000',
      });

      // Duplicate sale lines for same product exceeding available stock -> rejected.
      await expectLater(
        txRunner.runInTransaction(
          (tx) => recordSale(
            saleId: saleId,
            lines: <SaleStockDeductionLine>[
              SaleStockDeductionLine(
                productId: seeded.saleableId,
                quantity: ScaledQuantity.fromInt(8),
              ),
              SaleStockDeductionLine(
                productId: seeded.saleableId,
                quantity: ScaledQuantity.fromInt(8),
              ),
            ],
            createdByUserId: 1,
            tx: tx,
          ),
        ),
        throwsA(isA<InsufficientStockFailure>()),
      );

      // Valid sale deduction of 12 -> balance becomes 3.
      final saleMove = await txRunner.runInTransaction(
        (tx) => recordSale(
          saleId: saleId,
          lines: <SaleStockDeductionLine>[
            SaleStockDeductionLine(
              productId: seeded.saleableId,
              quantity: ScaledQuantity.fromInt(12),
            ),
          ],
          createdByUserId: 1,
          tx: tx,
        ),
      );
      expect(saleMove.movementType, StockMovementType.sale);
      expect(saleMove.direction, MovementDirection.outDirection);
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(3000));

      // Trying to reverse the +5 receipt while balance is 3 would drive balance to -2 -> rejected!
      await expectLater(
        reverseMovement(movementId: receipt.id),
        throwsA(isA<InsufficientStockFailure>()),
      );
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(3000));

      // Reverse the sale movement -> balance restored to 15!
      final saleCorrection = await txRunner.runInTransaction(
        (tx) => reverseSale(
          saleId: saleId,
          reason: 'إلغاء الفاتورة',
          createdByUserId: 1,
          tx: tx,
        ),
      );
      expect(saleCorrection.movementType, StockMovementType.correction);
      expect(saleCorrection.direction, MovementDirection.inDirection);
      expect(saleCorrection.reversedId, saleMove.id);
      expect(saleCorrection.saleId, isNull);
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(15000));

      // Second reversal of the same sale movement fails with AlreadyReversedFailure.
      await expectLater(
        txRunner.runInTransaction(
          (tx) => reverseSale(saleId: saleId, createdByUserId: 1, tx: tx),
        ),
        throwsA(isA<AlreadyReversedFailure>()),
      );

      // Now reversing receipt (+5) succeeds -> balance becomes 10.
      await reverseMovement(movementId: receipt.id);
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(10000));

      final ledger = await getLedger(productId: seeded.saleableId);
      final reversedSaleEntry = ledger.firstWhere((e) => e.id == saleMove.id);
      expect(reversedSaleEntry.status, LedgerStatus.reversed);
      expect(reversedSaleEntry.reversedByMovementId, saleCorrection.id);
      expect(opening.id, isPositive);
    });

    test('supports multi-warehouse balances, multi-line transfer, multi-attachments, reversal checks, and atomic direct edit rollback', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final appDb = await container.read(appDatabaseProvider.future);
      final paths = await container.read(appPathsProvider.future);
      final seeded = await _seedProducts(appDb);
      final createWarehouse = await container.read(
        createWarehouseUseCaseProvider.future,
      );
      final branch = await createWarehouse('مخزن الفرع');

      final postOpening = await container.read(
        postOpeningBalanceUseCaseProvider.future,
      );
      final postReceipt = await container.read(
        postReceiptUseCaseProvider.future,
      );
      final postIssue = await container.read(postIssueUseCaseProvider.future);
      final postTransfer = await container.read(
        postWarehouseTransferUseCaseProvider.future,
      );
      final updateMovement = await container.read(
        updateStockMovementUseCaseProvider.future,
      );
      final getDetails = await container.read(
        getStockMovementDetailsUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getProductBalanceUseCaseProvider.future,
      );
      final reverseMovement = await container.read(
        reverseStockMovementUseCaseProvider.future,
      );
      final stageDoc = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );

      // Opening for saleable (10) and consumable (4) in warehouse #1.
      await postOpening(
        productId: seeded.saleableId,
        quantity: const ScaledQuantity(10000),
        warehouseId: 1,
      );
      await postOpening(
        productId: seeded.consumableId,
        quantity: const ScaledQuantity(4000),
        warehouseId: 1,
      );

      // Multi-product receipt (+5 saleable, +6 consumable) into warehouse #1 with 2 photos.
      final draft1 = await stageDoc(
        bytes: _makeTestJpegBytes(),
        documentType: DocumentType.receiptSlip,
        originalFileName: 'r1.jpg',
      );
      final draft2 = await stageDoc(
        bytes: _makeTestJpegBytes(),
        documentType: DocumentType.receiptSlip,
        originalFileName: 'r2.jpg',
      );
      final receipt = await postReceipt(
        warehouseId: 1,
        lines: <StockMovementLineInput>[
          StockMovementLineInput(
            productId: seeded.saleableId,
            quantity: const ScaledQuantity(5000),
          ),
          StockMovementLineInput(
            productId: seeded.consumableId,
            quantity: const ScaledQuantity(6000),
          ),
        ],
        documentDrafts: <PendingDocumentDraft>[draft1, draft2],
      );
      expect(
        await getBalance(seeded.saleableId, warehouseId: 1),
        const ScaledQuantity(15000),
      );
      expect(
        await getBalance(seeded.saleableId, warehouseId: branch.id),
        ScaledQuantity.zero,
      );

      final receiptDetails = await getDetails(receipt.id);
      expect(receiptDetails, isNotNull);
      expect(receiptDetails!.lines, hasLength(2));
      expect(receiptDetails.effectiveAttachments, hasLength(2));
      expect(_listPermanentDocumentFiles(paths), hasLength(2));

      // Transfer 8 saleable and 3 consumable from warehouse #1 to branch.
      final transfer = await postTransfer(
        sourceWarehouseId: 1,
        targetWarehouseId: branch.id,
        lines: <StockMovementLineInput>[
          StockMovementLineInput(
            productId: seeded.saleableId,
            quantity: const ScaledQuantity(8000),
          ),
          StockMovementLineInput(
            productId: seeded.consumableId,
            quantity: const ScaledQuantity(3000),
          ),
        ],
        description: 'تحويل للفرع',
      );
      expect(transfer.movementType, StockMovementType.transfer);
      expect(
        await getBalance(seeded.saleableId, warehouseId: 1),
        const ScaledQuantity(7000),
      );
      expect(
        await getBalance(seeded.saleableId, warehouseId: branch.id),
        const ScaledQuantity(8000),
      );
      expect(
        await getBalance(seeded.consumableId, warehouseId: 1),
        const ScaledQuantity(7000),
      );
      expect(
        await getBalance(seeded.consumableId, warehouseId: branch.id),
        const ScaledQuantity(3000),
      );
      // Global sum ignores net-zero transfers.
      expect(await getBalance(seeded.saleableId), const ScaledQuantity(15000));

      final transferDetails = await getDetails(transfer.id);
      expect(transferDetails!.warehouseName, 'المخزن الرئيسي');
      expect(transferDetails.targetWarehouseName, 'مخزن الفرع');

      // Spend 6 from branch -> now reversing the 8-unit transfer must fail!
      await postIssue(
        productId: seeded.saleableId,
        quantity: const ScaledQuantity(6000),
        warehouseId: branch.id,
      );
      expect(
        await getBalance(seeded.saleableId, warehouseId: branch.id),
        const ScaledQuantity(2000),
      );

      await expectLater(
        reverseMovement(movementId: transfer.id),
        throwsA(isA<InsufficientStockFailure>()),
      );

      // Direct edit: reducing receipt saleable below transferred-out amount fails & rolls back!
      // Warehouse 1 currently has 7 saleable; receipt gave +5. Setting receipt to +0 is impossible anyway,
      // and setting receipt saleable to 1 fails when reducing further after another issue of 6.
      await postIssue(
        productId: seeded.saleableId,
        quantity: const ScaledQuantity(6000),
        warehouseId: 1,
      ); // Warehouse 1 now has 1 saleable.
      await expectLater(
        updateMovement(
          movementId: receipt.id,
          warehouseId: 1,
          lines: <StockMovementLineInput>[
            StockMovementLineInput(
              productId: seeded.saleableId,
              quantity: const ScaledQuantity(2000), // drops balance by 3 -> -2!
            ),
            StockMovementLineInput(
              productId: seeded.consumableId,
              quantity: const ScaledQuantity(6000),
            ),
          ],
          occurredAt: clock.now(),
        ),
        throwsA(isA<InsufficientStockFailure>()),
      );
      // Rollback preserved balance (1) and both attachments!
      expect(
        await getBalance(seeded.saleableId, warehouseId: 1),
        const ScaledQuantity(1000),
      );
      expect(
        (await getDetails(receipt.id))!.effectiveAttachments,
        hasLength(2),
      );

      // Valid direct edit on receipt: increase quantity (+5 -> +9) and remove 1 photo, add 1 new photo.
      final draft3 = await stageDoc(
        bytes: _makeTestJpegBytes(),
        documentType: DocumentType.receiptSlip,
        originalFileName: 'r3.jpg',
      );
      final existingAttachmentId = receiptDetails.effectiveAttachments.first.id;
      await updateMovement(
        movementId: receipt.id,
        warehouseId: 1,
        lines: <StockMovementLineInput>[
          StockMovementLineInput(
            productId: seeded.saleableId,
            quantity: const ScaledQuantity(9000),
          ),
          StockMovementLineInput(
            productId: seeded.consumableId,
            quantity: const ScaledQuantity(6000),
          ),
        ],
        occurredAt: clock.now(),
        description: 'توريد معدل',
        addedDocuments: <PendingDocumentDraft>[draft3],
        removedDocumentIds: <int>[existingAttachmentId],
      );
      expect(
        await getBalance(seeded.saleableId, warehouseId: 1),
        const ScaledQuantity(5000),
      );
      final updatedDetails = await getDetails(receipt.id);
      expect(updatedDetails!.description, 'توريد معدل');
      expect(updatedDetails.effectiveAttachments, hasLength(2));
      expect(
        updatedDetails.effectiveAttachments.any(
          (d) => d.originalFileName == 'r3.jpg',
        ),
        isTrue,
      );
      // Physical removed file was cleaned up after commit -> still 2 files total!
      expect(_listPermanentDocumentFiles(paths), hasLength(2));
    });
  });
}

class _FailOnCommitStorage extends LocalDocumentStorage {
  _FailOnCommitStorage(this._delegate)
    : super(
        appPaths: AppPaths(Directory.systemTemp.path),
        tempDirectoryProvider: FixedTempDirectoryProvider(Directory.systemTemp),
      );

  final LocalDocumentStorage _delegate;

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) =>
      _delegate.readDocumentBytes(pathOrRelativePath);

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      _delegate.allocateRelativeDocumentPath(createdAt: createdAt);

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    throw const DocumentStorageFailure(cause: 'Simulated storage failure');
  }
}
