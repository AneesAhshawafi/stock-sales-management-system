import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/ledger_status.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_ledger_entry.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line_input.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_product_balance_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_ledger_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_movement_details_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/has_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/is_receipt_document_required_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/post_issue_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/post_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/post_receipt_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/post_warehouse_transfer_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/record_sale_deduction_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/resolve_active_user_id_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/update_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

class _FixedClock implements Clock {
  _FixedClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;
}

class _DummyTxContext implements TransactionContext {}

class _RecordingInventoryRepository implements InventoryRepository {
  int resolvedActiveUserId = 2;
  bool receiptDocRequired = false;
  ScaledQuantity nextBalance = const ScaledQuantity(5000);
  bool nextHasOpening = true;

  String? lastSearchQuery;
  bool? lastActiveOnly;
  int? lastProductId;
  ScaledQuantity? lastQuantity;
  DateTime? lastOccurredAt;
  String? lastDescription;
  String? lastDocumentNumber;
  PendingDocumentDraft? lastDraft;
  bool? lastAdoptZeroOpening;
  int? lastUserId;
  int? lastSaleId;
  int? lastMovementId;
  List<SaleStockDeductionLine>? lastSaleLines;
  StockMovementType? lastLedgerType;
  DateTime? lastLedgerDay;
  int? lastLedgerLimit;
  int? lastLedgerOffset;

  StockMovement _sampleMovement({
    int id = 1,
    StockMovementType type = StockMovementType.opening,
    MovementDirection direction = MovementDirection.inDirection,
  }) {
    final now = lastOccurredAt ?? DateTime(2026, 12, 4, 10, 0);
    return StockMovement(
      id: id,
      movementType: type,
      direction: direction,
      occurredAt: now,
      description: lastDescription,
      documentNumber: lastDocumentNumber,
      saleId: lastSaleId,
      createdByUserId: lastUserId ?? resolvedActiveUserId,
      status: LedgerStatus.posted,
      createdAt: now,
      lines: <StockMovementLine>[
        StockMovementLine(
          id: 1,
          movementId: id,
          productId: lastProductId ?? 1,
          quantity: lastQuantity ?? ScaledQuantity.one,
        ),
      ],
    );
  }

  int? lastWarehouseId;
  int? lastTargetWarehouseId;
  List<StockMovementLineInput>? lastMovementLines;
  StockLedgerEntry? nextDetails;

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    lastSearchQuery = searchQuery;
    lastActiveOnly = activeOnly;
    lastWarehouseId = warehouseId;
    return const <ProductStockSummary>[
      ProductStockSummary(
        productId: 1,
        productName: 'سكر أبيض',
        productType: ProductType.saleable,
        unitName: 'كيس',
        currentBalance: ScaledQuantity(5000),
        lowStockThreshold: ScaledQuantity(2000),
        hasOpeningBalance: true,
        isLowStock: false,
        isActive: true,
      ),
    ];
  }

  @override
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    lastProductId = productId;
    lastWarehouseId = warehouseId;
    return nextBalance;
  }

  @override
  Future<bool> hasOpeningBalance(
    int productId, {
    int warehouseId = 1,
    TransactionContext? tx,
  }) async {
    lastProductId = productId;
    lastWarehouseId = warehouseId;
    return nextHasOpening;
  }

  @override
  Future<StockMovement> postOpeningBalance({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastProductId = productId;
    lastQuantity = quantity;
    lastOccurredAt = occurredAt;
    lastWarehouseId = warehouseId;
    lastDescription = description;
    lastUserId = createdByUserId;
    return _sampleMovement(type: StockMovementType.opening);
  }

  @override
  Future<StockMovement> postReceipt({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastProductId = productId ?? lines?.first.productId;
    lastQuantity = quantity ?? lines?.first.quantity;
    lastMovementLines = lines;
    lastOccurredAt = occurredAt;
    lastWarehouseId = warehouseId;
    lastDescription = description;
    lastDocumentNumber = documentNumber;
    lastDraft =
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first);
    lastAdoptZeroOpening = adoptZeroOpeningIfMissing;
    lastUserId = createdByUserId;
    return _sampleMovement(type: StockMovementType.receipt);
  }

  @override
  Future<StockMovement> postIssue({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastProductId = productId ?? lines?.first.productId;
    lastQuantity = quantity ?? lines?.first.quantity;
    lastMovementLines = lines;
    lastOccurredAt = occurredAt;
    lastWarehouseId = warehouseId;
    lastDescription = description;
    lastDocumentNumber = documentNumber;
    lastDraft =
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first);
    lastUserId = createdByUserId;
    return _sampleMovement(
      type: StockMovementType.issue,
      direction: MovementDirection.outDirection,
    );
  }

  @override
  Future<StockMovement> postTransfer({
    required int sourceWarehouseId,
    required int targetWarehouseId,
    required List<StockMovementLineInput> lines,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    bool adoptZeroOpeningIfMissing = false,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastWarehouseId = sourceWarehouseId;
    lastTargetWarehouseId = targetWarehouseId;
    lastMovementLines = lines;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastDocumentNumber = documentNumber;
    lastUserId = createdByUserId;
    return _sampleMovement(
      type: StockMovementType.transfer,
      direction: MovementDirection.outDirection,
    );
  }

  @override
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    int warehouseId = 1,
    String? description,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    lastSaleId = saleId;
    lastSaleLines = lines;
    lastOccurredAt = occurredAt;
    lastWarehouseId = warehouseId;
    lastDescription = description;
    lastUserId = createdByUserId;
    return _sampleMovement(
      type: StockMovementType.sale,
      direction: MovementDirection.outDirection,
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
    lastSaleId = saleId;
    lastSaleLines = lines;
    lastOccurredAt = occurredAt;
    lastWarehouseId = warehouseId;
    lastDescription = description;
    return _sampleMovement(
      type: StockMovementType.sale,
      direction: MovementDirection.outDirection,
    );
  }

  @override
  Future<StockMovement> updateMovement({
    required int movementId,
    required int warehouseId,
    int? targetWarehouseId,
    required List<StockMovementLineInput> lines,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    bool adoptZeroOpeningIfMissing = false,
    TransactionContext? tx,
  }) async {
    lastMovementId = movementId;
    lastWarehouseId = warehouseId;
    lastTargetWarehouseId = targetWarehouseId;
    lastMovementLines = lines;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastDocumentNumber = documentNumber;
    return _sampleMovement(type: StockMovementType.receipt);
  }

  @override
  Future<StockLedgerEntry?> getMovementDetails(
    int movementId, {
    TransactionContext? tx,
  }) async {
    lastMovementId = movementId;
    return nextDetails;
  }

  @override
  Future<StockMovement> reverseMovement({
    required int movementId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastMovementId = movementId;
    lastOccurredAt = occurredAt;
    lastDescription = reason;
    lastUserId = createdByUserId;
    return _sampleMovement(
      type: StockMovementType.correction,
      direction: MovementDirection.outDirection,
    );
  }

  @override
  Future<StockMovement> reverseSaleStockMovement({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    lastSaleId = saleId;
    lastOccurredAt = occurredAt;
    lastDescription = reason;
    lastUserId = createdByUserId;
    return _sampleMovement(
      type: StockMovementType.correction,
      direction: MovementDirection.inDirection,
    );
  }

  @override
  Future<List<StockLedgerEntry>> getStockLedger({
    int? productId,
    int? warehouseId,
    StockMovementType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    lastProductId = productId;
    lastWarehouseId = warehouseId;
    lastLedgerType = type;
    lastLedgerDay = day;
    lastLedgerLimit = limit;
    lastLedgerOffset = offset;
    return const <StockLedgerEntry>[];
  }

  @override
  Future<bool> isReceiptDocumentRequired({TransactionContext? tx}) async {
    return receiptDocRequired;
  }

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) async {
    return resolvedActiveUserId;
  }
}

void main() {
  late _FixedClock clock;
  late _RecordingInventoryRepository repo;

  setUp(() {
    clock = _FixedClock(DateTime(2026, 12, 4, 14, 0));
    repo = _RecordingInventoryRepository();
  });

  group('Inventory UseCases validation and delegation', () {
    test(
      'GetStockSummariesUseCase trims search query and forwards activeOnly',
      () async {
        final useCase = GetStockSummariesUseCase(repo);
        final results = await useCase(
          searchQuery: '  سكر  ',
          activeOnly: false,
        );

        expect(results, hasLength(1));
        expect(repo.lastSearchQuery, 'سكر');
        expect(repo.lastActiveOnly, isFalse);
      },
    );

    test(
      'GetProductBalanceUseCase & HasOpeningBalanceUseCase validate productId',
      () async {
        final getBalance = GetProductBalanceUseCase(repo);
        final hasOpening = HasOpeningBalanceUseCase(repo);

        expect(await getBalance(5), const ScaledQuantity(5000));
        expect(repo.lastProductId, 5);
        expect(await hasOpening(5), isTrue);

        expect(() => getBalance(0), throwsA(isA<NotFoundFailure>()));
        expect(() => hasOpening(-1), throwsA(isA<NotFoundFailure>()));
      },
    );

    test('ResolveActiveUserIdUseCase resolves fallback and validates explicit userId', () async {
      final useCase = ResolveActiveUserIdUseCase(repo);

      expect(await useCase(), 2);
      expect(await useCase(createdByUserId: 7), 7);
      await expectLater(
        useCase(createdByUserId: 0),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('PostOpeningBalanceUseCase allows >= 0, rejects negative, and normalizes optional text', () async {
      final useCase = PostOpeningBalanceUseCase(repo, clock);

      await useCase(
        productId: 3,
        quantity: ScaledQuantity.zero,
        description: '   ',
      );
      expect(repo.lastProductId, 3);
      expect(repo.lastQuantity, ScaledQuantity.zero);
      expect(repo.lastDescription, isNull);
      expect(repo.lastOccurredAt, clock.current);
      expect(repo.lastUserId, 2);

      await expectLater(
        useCase(productId: 0, quantity: ScaledQuantity.one),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        useCase(productId: 3, quantity: const ScaledQuantity(-1)),
        throwsA(
          isA<InvalidQuantityFailure>().having(
            (e) => e.message,
            'message',
            AppErrorMessages.quantityMustBeNonNegative,
          ),
        ),
      );
    });

    test('PostReceiptUseCase requires strictly positive quantity and forwards flags/draft', () async {
      final useCase = PostReceiptUseCase(repo, clock);
      const draft = PendingDocumentDraft(
        tempFilePath: '/tmp/doc.jpg',
        documentType: DocumentType.receiptSlip,
        originalFileName: 'doc.jpg',
      );

      await useCase(
        productId: 4,
        quantity: ScaledQuantity.parseDecimal('2.5'),
        description: '  توريد  ',
        documentNumber: '  R-10 ',
        documentDraft: draft,
        adoptZeroOpeningIfMissing: true,
        createdByUserId: 5,
      );

      expect(repo.lastProductId, 4);
      expect(repo.lastQuantity, const ScaledQuantity(2500));
      expect(repo.lastDescription, 'توريد');
      expect(repo.lastDocumentNumber, 'R-10');
      expect(repo.lastDraft, draft);
      expect(repo.lastAdoptZeroOpening, isTrue);
      expect(repo.lastUserId, 5);

      await expectLater(
        useCase(productId: 4, quantity: ScaledQuantity.zero),
        throwsA(
          isA<InvalidQuantityFailure>().having(
            (e) => e.message,
            'message',
            AppErrorMessages.quantityMustBePositive,
          ),
        ),
      );
      await expectLater(
        useCase(productId: 0, quantity: ScaledQuantity.one),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('PostIssueUseCase requires strictly positive quantity', () async {
      final useCase = PostIssueUseCase(repo, clock);

      await useCase(productId: 2, quantity: ScaledQuantity.one);
      expect(repo.lastProductId, 2);
      expect(repo.lastQuantity, ScaledQuantity.one);

      await expectLater(
        useCase(productId: 2, quantity: ScaledQuantity.zero),
        throwsA(isA<InvalidQuantityFailure>()),
      );
      await expectLater(
        useCase(productId: 2, quantity: const ScaledQuantity(-500)),
        throwsA(isA<InvalidQuantityFailure>()),
      );
    });

    test('RecordSaleDeductionUseCase validates saleId, userId, non-empty lines, and positive quantities', () async {
      final useCase = RecordSaleDeductionUseCase(repo, clock);
      final tx = _DummyTxContext();

      await useCase(
        saleId: 10,
        lines: const <SaleStockDeductionLine>[
          SaleStockDeductionLine(productId: 1, quantity: ScaledQuantity(1500)),
        ],
        createdByUserId: 3,
        tx: tx,
      );
      expect(repo.lastSaleId, 10);
      expect(repo.lastSaleLines, hasLength(1));
      expect(repo.lastUserId, 3);

      expect(
        () => useCase(
          saleId: 0,
          lines: const <SaleStockDeductionLine>[
            SaleStockDeductionLine(productId: 1, quantity: ScaledQuantity.one),
          ],
          createdByUserId: 1,
          tx: tx,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => useCase(
          saleId: 10,
          lines: const <SaleStockDeductionLine>[],
          createdByUserId: 1,
          tx: tx,
        ),
        throwsA(isA<EmptyInvoiceFailure>()),
      );
      expect(
        () => useCase(
          saleId: 10,
          lines: const <SaleStockDeductionLine>[
            SaleStockDeductionLine(productId: 1, quantity: ScaledQuantity.zero),
          ],
          createdByUserId: 1,
          tx: tx,
        ),
        throwsA(isA<InvalidQuantityFailure>()),
      );
    });

    test('ReverseStockMovementUseCase & ReverseSaleStockMovementUseCase validate IDs', () async {
      final reverseMovement = ReverseStockMovementUseCase(repo, clock);
      final reverseSale = ReverseSaleStockMovementUseCase(repo, clock);
      final tx = _DummyTxContext();

      await reverseMovement(movementId: 12, reason: '  خطأ إدخال  ');
      expect(repo.lastMovementId, 12);
      expect(repo.lastDescription, 'خطأ إدخال');
      expect(repo.lastUserId, 2);

      await expectLater(
        reverseMovement(movementId: 0),
        throwsA(isA<NotFoundFailure>()),
      );

      await reverseSale(saleId: 9, createdByUserId: 4, tx: tx);
      expect(repo.lastSaleId, 9);
      expect(repo.lastUserId, 4);

      expect(
        () => reverseSale(saleId: 0, createdByUserId: 1, tx: tx),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('GetStockLedgerUseCase & IsReceiptDocumentRequiredUseCase validate and forward', () async {
      final getLedger = GetStockLedgerUseCase(repo);
      final isDocReq = IsReceiptDocumentRequiredUseCase(repo);

      repo.receiptDocRequired = true;
      expect(await isDocReq(), isTrue);

      final day = DateTime(2026, 12, 4);
      await getLedger(
        productId: 2,
        type: StockMovementType.receipt,
        day: day,
        limit: 20,
        offset: 5,
      );
      expect(repo.lastProductId, 2);
      expect(repo.lastLedgerType, StockMovementType.receipt);
      expect(repo.lastLedgerDay, day);
      expect(repo.lastLedgerLimit, 20);
      expect(repo.lastLedgerOffset, 5);

      expect(() => getLedger(productId: 0), throwsA(isA<ValidationFailure>()));
      expect(
        () => getLedger(warehouseId: 0),
        throwsA(isA<ValidationFailure>()),
      );
      expect(() => getLedger(limit: 0), throwsA(isA<ValidationFailure>()));
      expect(() => getLedger(offset: -1), throwsA(isA<ValidationFailure>()));
    });

    test('PostWarehouseTransferUseCase validates warehouses and distinct positive lines', () async {
      final useCase = PostWarehouseTransferUseCase(repo, clock);

      await expectLater(
        useCase(
          sourceWarehouseId: 1,
          targetWarehouseId: 1,
          lines: const <StockMovementLineInput>[
            StockMovementLineInput(productId: 1, quantity: ScaledQuantity.one),
          ],
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await expectLater(
        useCase(
          sourceWarehouseId: 1,
          targetWarehouseId: 2,
          lines: const <StockMovementLineInput>[
            StockMovementLineInput(productId: 1, quantity: ScaledQuantity.one),
            StockMovementLineInput(productId: 1, quantity: ScaledQuantity.one),
          ],
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await useCase(
        sourceWarehouseId: 1,
        targetWarehouseId: 2,
        lines: const <StockMovementLineInput>[
          StockMovementLineInput(productId: 1, quantity: ScaledQuantity(2000)),
          StockMovementLineInput(productId: 2, quantity: ScaledQuantity(3000)),
        ],
        description: ' نقل للفرع ',
      );
      expect(repo.lastWarehouseId, 1);
      expect(repo.lastTargetWarehouseId, 2);
      expect(repo.lastMovementLines, hasLength(2));
      expect(repo.lastDescription, 'نقل للفرع');
    });

    test('UpdateStockMovementUseCase & GetStockMovementDetailsUseCase validate inputs and forward cleanly', () async {
      final updateUseCase = UpdateStockMovementUseCase(repo);
      final detailsUseCase = GetStockMovementDetailsUseCase(repo);

      expect(() => detailsUseCase(0), throwsA(isA<NotFoundFailure>()));
      await detailsUseCase(15);
      expect(repo.lastMovementId, 15);

      expect(
        () => updateUseCase(
          movementId: 0,
          warehouseId: 1,
          lines: const <StockMovementLineInput>[
            StockMovementLineInput(productId: 1, quantity: ScaledQuantity.one),
          ],
          occurredAt: clock.now(),
        ),
        throwsA(isA<NotFoundFailure>()),
      );

      expect(
        () => updateUseCase(
          movementId: 5,
          warehouseId: 1,
          targetWarehouseId: 1,
          lines: const <StockMovementLineInput>[
            StockMovementLineInput(productId: 1, quantity: ScaledQuantity.one),
          ],
          occurredAt: clock.now(),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      await updateUseCase(
        movementId: 5,
        warehouseId: 2,
        lines: const <StockMovementLineInput>[
          StockMovementLineInput(productId: 1, quantity: ScaledQuantity.zero),
        ],
        occurredAt: clock.now(),
        description: '  تحديث  ',
      );
      expect(repo.lastMovementId, 5);
      expect(repo.lastWarehouseId, 2);
      expect(repo.lastDescription, 'تحديث');
    });
  });
}
