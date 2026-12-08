import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_ledger_entry.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/update_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/ledger_status.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/record_sale_deduction_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/update_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_details.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_filter.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line_input.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_status.dart';
import 'package:stock_sales_management_system/features/sales/domain/repositories/sales_repository.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/create_and_post_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/reverse_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/update_sale_usecase.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _FakeTx implements TransactionContext {}

class _FakeTransactionRunner implements TransactionRunner {
  int runCount = 0;

  @override
  Future<T> runInTransaction<T>(
    Future<T> Function(TransactionContext tx) action,
  ) {
    runCount++;
    return action(_FakeTx());
  }
}

class _FakeSalesRepository implements SalesRepository {
  int activeUserId = 1;
  int salesWarehouseId = 1;
  Sale? lastInsertedSale;
  Sale? lastUpdatedSale;
  int? lastReversedSaleId;
  bool shouldThrowConsumable = false;
  List<PendingDocumentDraft> lastAddedDocs = const <PendingDocumentDraft>[];
  List<int> lastRemovedDocIds = const <int>[];
  List<String> cleanedPaths = <String>[];

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) async =>
      activeUserId;

  @override
  Future<int> resolveSalesWarehouseId({TransactionContext? tx}) async =>
      salesWarehouseId;

  @override
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
    int warehouseId = 1,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  }) async {
    if (shouldThrowConsumable) {
      throw const ConsumableNotSaleableFailure(productId: 99);
    }
    var total = Money.zero;
    final saleLines = <SaleLine>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineTotal = line.lineTotal;
      total = total + lineTotal;
      saleLines.add(
        SaleLine(
          id: i + 1,
          saleId: 10,
          productId: line.productId,
          quantity: line.quantity,
          unitPrice: line.unitPrice,
          lineTotal: lineTotal,
        ),
      );
    }
    final sale = Sale(
      id: 10,
      invoiceNumber: 'INV-20261204-0001',
      warehouseId: warehouseId,
      occurredAt: occurredAt,
      createdByUserId: createdByUserId,
      status: SaleStatus.posted,
      total: total,
      createdAt: occurredAt,
      lines: saleLines,
    );
    lastInsertedSale = sale;
    return sale;
  }

  @override
  Future<Sale> updatePostedSale({
    required int saleId,
    required DateTime occurredAt,
    int? warehouseId,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  }) async {
    var total = Money.zero;
    final saleLines = <SaleLine>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineTotal = line.lineTotal;
      total = total + lineTotal;
      saleLines.add(
        SaleLine(
          id: i + 1,
          saleId: saleId,
          productId: line.productId,
          quantity: line.quantity,
          unitPrice: line.unitPrice,
          lineTotal: lineTotal,
        ),
      );
    }
    final sale = Sale(
      id: saleId,
      invoiceNumber: 'INV-20261204-0001',
      warehouseId: warehouseId ?? salesWarehouseId,
      occurredAt: occurredAt,
      createdByUserId: activeUserId,
      status: SaleStatus.posted,
      total: total,
      createdAt: occurredAt,
      lines: saleLines,
    );
    lastUpdatedSale = sale;
    return sale;
  }

  @override
  Future<List<String>> syncSaleDocuments({
    required int saleId,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    required TransactionContext tx,
  }) async {
    lastAddedDocs = addedDocuments;
    lastRemovedDocIds = removedDocumentIds;
    return removedDocumentIds
        .map((id) => 'documents/2026/12/doc_$id.jpg')
        .toList();
  }

  @override
  Future<void> cleanupDocumentFiles(List<String> relativePaths) async {
    cleanedPaths.addAll(relativePaths);
  }

  @override
  Future<Sale> markSaleReversed({
    required int saleId,
    required TransactionContext tx,
  }) async {
    lastReversedSaleId = saleId;
    return Sale(
      id: saleId,
      invoiceNumber: 'INV-20261204-0001',
      occurredAt: DateTime(2026, 12, 4, 10),
      createdByUserId: 1,
      status: SaleStatus.reversed,
      total: const Money(5000),
      createdAt: DateTime(2026, 12, 4, 10),
    );
  }

  @override
  Future<List<Sale>> getSales({
    SaleFilter? filter,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async => const <Sale>[];

  @override
  Future<SaleDetails> getSaleDetails(
    int saleId, {
    TransactionContext? tx,
  }) async => throw UnimplementedError();
}

class _FakeInventoryRepository implements InventoryRepository {
  int? recordedSaleId;
  int? recordedWarehouseId;
  List<SaleStockDeductionLine>? recordedLines;
  int? updatedSaleId;
  int? updatedWarehouseId;
  int? reversedSaleId;

  @override
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    recordedSaleId = saleId;
    recordedWarehouseId = warehouseId;
    recordedLines = lines;
    return StockMovement(
      id: 1,
      movementType: StockMovementType.sale,
      direction: MovementDirection.outDirection,
      occurredAt: occurredAt,
      warehouseId: warehouseId,
      saleId: saleId,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<StockMovement> updateSaleStockMovement({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    required int warehouseId,
    String? description,
    required TransactionContext tx,
  }) async {
    updatedSaleId = saleId;
    updatedWarehouseId = warehouseId;
    recordedLines = lines;
    return StockMovement(
      id: 1,
      movementType: StockMovementType.sale,
      direction: MovementDirection.outDirection,
      occurredAt: occurredAt,
      warehouseId: warehouseId,
      saleId: saleId,
      createdByUserId: 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<StockMovement> reverseSaleStockMovement({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    reversedSaleId = saleId;
    return StockMovement(
      id: 2,
      movementType: StockMovementType.correction,
      direction: MovementDirection.inDirection,
      occurredAt: occurredAt,
      saleId: saleId,
      reversedId: 1,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCashboxRepository implements CashboxRepository {
  bool requireZeroOpeningConfirmation = false;
  int? recordedSaleId;
  Money? recordedAmount;
  int? updatedSaleId;
  Money? updatedAmount;
  bool? lastAdoptZeroOpening;
  int? reversedSaleId;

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
    if (requireZeroOpeningConfirmation && !adoptZeroOpeningIfMissing) {
      throw const ZeroOpeningConfirmationRequiredFailure(
        target: OpeningBalanceTarget.cashbox,
      );
    }
    recordedSaleId = saleId;
    recordedAmount = amount;
    lastAdoptZeroOpening = adoptZeroOpeningIfMissing;
    return CashLedgerEntry(
      id: 1,
      transactionType: CashTransactionType.sale,
      direction: CashDirection.inDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: saleId,
      reversedId: null,
      balanceBefore: Money.zero,
      balanceAfter: amount,
      createdByUserId: createdByUserId ?? 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<CashLedgerEntry> reverseSaleCashEntry({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    reversedSaleId = saleId;
    return CashLedgerEntry(
      id: 2,
      transactionType: CashTransactionType.correction,
      direction: CashDirection.outDirection,
      occurredAt: occurredAt,
      amount: const Money(5000),
      description: reason,
      saleId: saleId,
      reversedId: 1,
      balanceBefore: const Money(5000),
      balanceAfter: Money.zero,
      createdByUserId: createdByUserId ?? 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<CashLedgerEntry> updateSaleCashEntry({
    required int saleId,
    required Money newAmount,
    required DateTime occurredAt,
    String? description,
    required TransactionContext tx,
  }) async {
    updatedSaleId = saleId;
    updatedAmount = newAmount;
    return CashLedgerEntry(
      id: 1,
      transactionType: CashTransactionType.sale,
      direction: CashDirection.inDirection,
      occurredAt: occurredAt,
      amount: newAmount,
      description: description,
      saleId: saleId,
      reversedId: null,
      balanceBefore: Money.zero,
      balanceAfter: newAmount,
      createdByUserId: 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocumentsRepository implements DocumentsRepository {
  DocumentSourceType? savedSourceType;
  int? savedSourceId;
  int saveCount = 0;

  @override
  Future<DocumentAttachment> saveForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  }) async {
    savedSourceType = sourceType;
    savedSourceId = sourceId;
    saveCount++;
    return DocumentAttachment(
      id: saveCount,
      sourceType: sourceType,
      sourceId: sourceId,
      documentType: draft.documentType,
      relativePath: 'documents/2026/12/test.jpg',
      createdAt: DateTime(2026, 12, 4, 10),
    );
  }

  @override
  Future<List<DocumentAttachment>> saveAllForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    TransactionContext? tx,
  }) async => <DocumentAttachment>[
    for (final d in drafts)
      await saveForSource(
        sourceType: sourceType,
        sourceId: sourceId,
        draft: d,
        tx: tx,
      ),
  ];

  @override
  Future<DocumentAttachment?> getBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async => null;

  @override
  Future<List<DocumentAttachment>> listBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async => const <DocumentAttachment>[];

  @override
  Future<Map<int, List<DocumentAttachment>>> listBySourceIds({
    required DocumentSourceType sourceType,
    required List<int> sourceIds,
    TransactionContext? tx,
  }) async => const <int, List<DocumentAttachment>>{};

  @override
  Future<List<String>> deleteByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) async => const <String>[];

  @override
  Future<void> cleanupCommittedFiles(List<String> relativePaths) async {}

  @override
  String resolveAbsolutePath(String relativePath) => relativePath;
}

void main() {
  final fixedNow = DateTime(2026, 12, 4, 12, 30);
  late _FakeSalesRepository salesRepo;
  late _FakeInventoryRepository inventoryRepo;
  late _FakeCashboxRepository cashboxRepo;
  late _FakeDocumentsRepository documentsRepo;
  late _FakeTransactionRunner txRunner;
  late CreateAndPostSaleUseCase createAndPostSale;
  late UpdateSaleUseCase updateSale;
  late ReverseSaleUseCase reverseSale;

  setUp(() {
    salesRepo = _FakeSalesRepository();
    inventoryRepo = _FakeInventoryRepository();
    cashboxRepo = _FakeCashboxRepository();
    documentsRepo = _FakeDocumentsRepository();
    txRunner = _FakeTransactionRunner();

    final clock = _FixedClock(fixedNow);
    createAndPostSale = CreateAndPostSaleUseCase(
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
      commitPendingDocumentUseCase: CommitPendingDocumentUseCase(documentsRepo),
      clock: clock,
    );
    updateSale = UpdateSaleUseCase(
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
    reverseSale = ReverseSaleUseCase(
      salesRepository: salesRepo,
      transactionRunner: txRunner,
      reverseSaleStockMovementUseCase: ReverseSaleStockMovementUseCase(
        inventoryRepo,
        clock,
      ),
      reverseSaleCashEntryUseCase: ReverseSaleCashEntryUseCase(
        cashboxRepo,
        clock,
      ),
      clock: clock,
    );
  });

  group('CreateAndPostSaleUseCase', () {
    test('throws EmptyInvoiceFailure when lines list is empty', () async {
      await expectLater(
        () => createAndPostSale(lines: const <SaleLineInput>[]),
        throwsA(isA<EmptyInvoiceFailure>()),
      );
      expect(txRunner.runCount, 0);
    });

    test('throws InvalidQuantityFailure when quantity <= 0', () async {
      await expectLater(
        () => createAndPostSale(
          lines: const <SaleLineInput>[
            SaleLineInput(
              productId: 1,
              quantity: ScaledQuantity.zero,
              unitPrice: Money(1000),
            ),
          ],
        ),
        throwsA(isA<InvalidQuantityFailure>()),
      );
      expect(txRunner.runCount, 0);
    });

    test('throws InvalidPriceFailure when unitPrice <= 0', () async {
      await expectLater(
        () => createAndPostSale(
          lines: const <SaleLineInput>[
            SaleLineInput(
              productId: 1,
              quantity: ScaledQuantity.one,
              unitPrice: Money.zero,
            ),
          ],
        ),
        throwsA(isA<InvalidPriceFailure>()),
      );
      expect(txRunner.runCount, 0);
    });

    test('coordinates sale, stock deduction, cashbox inflow, and document in one tx', () async {
      final sale = await createAndPostSale(
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: 1,
            quantity: ScaledQuantity.fromInt(2),
            unitPrice: const Money(1500),
          ),
          const SaleLineInput(
            productId: 2,
            quantity: ScaledQuantity(1500),
            unitPrice: Money(2000),
          ),
        ],
        documentDraft: const PendingDocumentDraft(
          tempFilePath: '/tmp/doc.jpg',
          documentType: DocumentType.saleDocument,
        ),
      );

      expect(txRunner.runCount, 1);
      expect(sale.total, const Money(6000));
      expect(inventoryRepo.recordedSaleId, sale.id);
      expect(inventoryRepo.recordedLines?.length, 2);
      expect(cashboxRepo.recordedSaleId, sale.id);
      expect(cashboxRepo.recordedAmount, const Money(6000));
      expect(documentsRepo.savedSourceType, DocumentSourceType.sale);
      expect(documentsRepo.savedSourceId, sale.id);
    });

    test('propagates ZeroOpeningConfirmationRequiredFailure for cashbox and retries when adopted', () async {
      cashboxRepo.requireZeroOpeningConfirmation = true;

      await expectLater(
        () => createAndPostSale(
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: 1,
              quantity: ScaledQuantity.one,
              unitPrice: const Money(1000),
            ),
          ],
        ),
        throwsA(
          isA<ZeroOpeningConfirmationRequiredFailure>().having(
            (f) => f.target,
            'target',
            OpeningBalanceTarget.cashbox,
          ),
        ),
      );

      final retried = await createAndPostSale(
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: 1,
            quantity: ScaledQuantity.one,
            unitPrice: const Money(1000),
          ),
        ],
        adoptZeroOpeningIfMissing: true,
      );
      expect(retried.total, const Money(1000));
      expect(cashboxRepo.lastAdoptZeroOpening, isTrue);
    });
    test(
      'resolves linked salesWarehouseId and commits multiple documentDrafts',
      () async {
        salesRepo.salesWarehouseId = 3;
        final sale = await createAndPostSale(
          lines: <SaleLineInput>[
            SaleLineInput(
              productId: 1,
              quantity: ScaledQuantity.fromInt(2),
              unitPrice: const Money(1500),
            ),
          ],
          documentDrafts: const <PendingDocumentDraft>[
            PendingDocumentDraft(
              tempFilePath: '/tmp/doc1.jpg',
              documentType: DocumentType.saleDocument,
            ),
            PendingDocumentDraft(
              tempFilePath: '/tmp/doc2.jpg',
              documentType: DocumentType.saleDocument,
            ),
          ],
        );

        expect(sale.warehouseId, 3);
        expect(inventoryRepo.recordedWarehouseId, 3);
        expect(documentsRepo.saveCount, 2);
      },
    );
  });

  group('UpdateSaleUseCase', () {
    test(
      'rejects invalid saleId, empty lines, and non-positive quantity/price',
      () async {
        await expectLater(
          () => updateSale(
            saleId: 0,
            lines: <SaleLineInput>[
              SaleLineInput(
                productId: 1,
                quantity: ScaledQuantity.one,
                unitPrice: const Money(1000),
              ),
            ],
            occurredAt: fixedNow,
          ),
          throwsA(isA<NotFoundFailure>()),
        );
        await expectLater(
          () => updateSale(
            saleId: 10,
            lines: const <SaleLineInput>[],
            occurredAt: fixedNow,
          ),
          throwsA(isA<EmptyInvoiceFailure>()),
        );
        await expectLater(
          () => updateSale(
            saleId: 10,
            lines: const <SaleLineInput>[
              SaleLineInput(
                productId: 1,
                quantity: ScaledQuantity.zero,
                unitPrice: Money(1000),
              ),
            ],
            occurredAt: fixedNow,
          ),
          throwsA(isA<InvalidQuantityFailure>()),
        );
        expect(txRunner.runCount, 0);
      },
    );

    test('coordinates sale, stock, cashbox, doc sync, and post-commit cleanup atomically', () async {
      final editedAt = DateTime(2026, 12, 5, 9, 0);
      final updated = await updateSale(
        saleId: 10,
        warehouseId: 2,
        occurredAt: editedAt,
        lines: <SaleLineInput>[
          SaleLineInput(
            productId: 1,
            quantity: ScaledQuantity.fromInt(3),
            unitPrice: const Money(2000),
          ),
        ],
        addedDocuments: const <PendingDocumentDraft>[
          PendingDocumentDraft(
            tempFilePath: '/tmp/new_doc.jpg',
            documentType: DocumentType.saleDocument,
          ),
        ],
        removedDocumentIds: const <int>[7],
      );

      expect(txRunner.runCount, 1);
      expect(updated.warehouseId, 2);
      expect(updated.total, const Money(6000));
      expect(inventoryRepo.updatedSaleId, 10);
      expect(inventoryRepo.updatedWarehouseId, 2);
      expect(cashboxRepo.updatedSaleId, 10);
      expect(cashboxRepo.updatedAmount, const Money(6000));
      expect(salesRepo.lastAddedDocs.length, 1);
      expect(salesRepo.lastRemovedDocIds, <int>[7]);
      expect(salesRepo.cleanedPaths, <String>['documents/2026/12/doc_7.jpg']);
    });
  });

  group('ReverseSaleUseCase', () {
    test('throws ValidationFailure when saleId <= 0', () async {
      await expectLater(
        () => reverseSale(saleId: 0),
        throwsA(isA<ValidationFailure>()),
      );
      expect(txRunner.runCount, 0);
    });

    test('coordinates sale, stock, and cashbox reversals in one tx', () async {
      final reversed = await reverseSale(saleId: 10, reason: 'خطأ إدخال');

      expect(txRunner.runCount, 1);
      expect(reversed.status, SaleStatus.reversed);
      expect(salesRepo.lastReversedSaleId, 10);
      expect(inventoryRepo.reversedSaleId, 10);
      expect(cashboxRepo.reversedSaleId, 10);
    });
  });
}
