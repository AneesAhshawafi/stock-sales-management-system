import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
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
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/ledger_status.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/warehouses_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_warehouses_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/record_sale_deduction_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/update_sale_stock_movement_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/repositories/products_repository.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_products_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_details.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_filter.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line_input.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_status.dart';
import 'package:stock_sales_management_system/features/sales/domain/repositories/sales_repository.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/create_and_post_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/get_sale_details_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/get_sales_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/reverse_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/domain/usecases/update_sale_usecase.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/create_sale_screen.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/sale_details_screen.dart';
import 'package:stock_sales_management_system/features/sales/presentation/screens/sales_list_screen.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _FixedWorkingDateNotifier extends CentralWorkingDateNotifier {
  _FixedWorkingDateNotifier(this.initialDate);

  final DateTime initialDate;

  @override
  DateTime build() => initialDate;
}

class _FakeTx implements TransactionContext {}

class _FakeTransactionRunner implements TransactionRunner {
  @override
  Future<T> runInTransaction<T>(
    Future<T> Function(TransactionContext tx) action,
  ) => action(_FakeTx());
}

class _FakeProductsRepository implements ProductsRepository {
  _FakeProductsRepository(this.products);

  final List<Product> products;

  @override
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  }) async {
    return products.where((p) {
      if (filter.productType != null && p.productType != filter.productType) {
        return false;
      }
      if (filter.isActive != null && p.isActive != filter.isActive) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSalesRepository implements SalesRepository {
  List<Sale> sales = <Sale>[];
  SaleDetails? details;
  List<SaleLineInput>? lastSubmittedLines;
  DateTime? lastSubmittedOccurredAt;
  int? lastSubmittedWarehouseId;
  int? lastReversedSaleId;
  int? lastUpdatedSaleId;

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) async => 1;

  @override
  Future<int> resolveSalesWarehouseId({TransactionContext? tx}) async => 1;

  @override
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
    int warehouseId = 1,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  }) async {
    lastSubmittedLines = lines;
    lastSubmittedOccurredAt = occurredAt;
    lastSubmittedWarehouseId = warehouseId;
    var total = Money.zero;
    for (final line in lines) {
      total = total + line.lineTotal;
    }
    return Sale(
      id: 1,
      invoiceNumber: 'INV-20261204-0001',
      warehouseId: warehouseId,
      occurredAt: occurredAt,
      createdByUserId: createdByUserId,
      status: SaleStatus.posted,
      total: total,
      createdAt: occurredAt,
    );
  }

  @override
  Future<Sale> updatePostedSale({
    required int saleId,
    required DateTime occurredAt,
    int? warehouseId,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  }) async {
    lastUpdatedSaleId = saleId;
    lastSubmittedLines = lines;
    lastSubmittedOccurredAt = occurredAt;
    lastSubmittedWarehouseId = warehouseId ?? 1;
    var total = Money.zero;
    for (final line in lines) {
      total = total + line.lineTotal;
    }
    final updated = Sale(
      id: saleId,
      invoiceNumber: 'INV-20261204-0001',
      warehouseId: warehouseId ?? 1,
      occurredAt: occurredAt,
      createdByUserId: 1,
      status: SaleStatus.posted,
      total: total,
      createdAt: occurredAt,
    );
    return updated;
  }

  @override
  Future<List<String>> syncSaleDocuments({
    required int saleId,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    required TransactionContext tx,
  }) async => const <String>[];

  @override
  Future<void> cleanupDocumentFiles(List<String> relativePaths) async {}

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
  }) async {
    final query = filter?.searchQuery?.trim();
    if (query == null || query.isEmpty) {
      return sales;
    }
    return sales.where((s) => (s.invoiceNumber ?? '').contains(query)).toList();
  }

  @override
  Future<SaleDetails> getSaleDetails(
    int saleId, {
    TransactionContext? tx,
  }) async {
    return details!;
  }
}

class _FakeInventoryRepository implements InventoryRepository {
  List<ProductStockSummary> summaries = <ProductStockSummary>[];

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) async => summaries;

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
  bool? lastAdoptZeroOpening;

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

class _FakeWarehousesRepository implements WarehousesRepository {
  List<Warehouse> warehouses = <Warehouse>[
    Warehouse(
      id: 1,
      name: 'المخزن الرئيسي',
      isDefault: true,
      isActive: true,
      createdAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
  ];

  @override
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  }) async => warehouses;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDocumentsRepository implements DocumentsRepository {
  @override
  Future<DocumentAttachment> saveForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  }) => throw UnimplementedError();

  @override
  Future<List<DocumentAttachment>> saveAllForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    TransactionContext? tx,
  }) => throw UnimplementedError();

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

Widget _wrapTestApp(Widget child, List<dynamic> overrides) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  final fixedNow = DateTime(2026, 12, 4, 11, 30);

  late _FakeSalesRepository salesRepo;
  late _FakeInventoryRepository inventoryRepo;
  late _FakeCashboxRepository cashboxRepo;
  late _FakeDocumentsRepository documentsRepo;
  late _FakeWarehousesRepository warehousesRepo;
  late List<Product> catalog;

  setUp(() {
    salesRepo = _FakeSalesRepository();
    inventoryRepo = _FakeInventoryRepository();
    cashboxRepo = _FakeCashboxRepository();
    documentsRepo = _FakeDocumentsRepository();
    warehousesRepo = _FakeWarehousesRepository();
    inventoryRepo.summaries = <ProductStockSummary>[
      ProductStockSummary(
        productId: 1,
        productName: 'قهوة يمنية',
        productType: ProductType.saleable,
        unitName: 'كيلو',
        currentBalance: ScaledQuantity.fromInt(7),
        hasOpeningBalance: true,
        isLowStock: false,
        isActive: true,
      ),
      ProductStockSummary(
        productId: 2,
        productName: 'أكياس ورقية',
        productType: ProductType.consumable,
        unitName: 'حبة',
        currentBalance: ScaledQuantity.fromInt(50),
        hasOpeningBalance: true,
        isLowStock: false,
        isActive: true,
      ),
    ];
    catalog = <Product>[
      Product(
        id: 1,
        name: 'قهوة يمنية',
        productType: ProductType.saleable,
        unitId: 1,
        unitName: 'كيلو',
        sellingPrice: const Money(3000),
        isActive: true,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      ),
      Product(
        id: 2,
        name: 'أكياس ورقية',
        productType: ProductType.consumable,
        unitId: 1,
        unitName: 'حبة',
        isActive: true,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      ),
      Product(
        id: 3,
        name: 'منتج معطل',
        productType: ProductType.saleable,
        unitId: 1,
        unitName: 'حبة',
        sellingPrice: const Money(500),
        isActive: false,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      ),
    ];
  });

  List<dynamic> buildOverrides() {
    final clock = _FixedClock(fixedNow);
    final txRunner = _FakeTransactionRunner();
    return [
      getProductsUseCaseProvider.overrideWith(
        (ref) async => GetProductsUseCase(_FakeProductsRepository(catalog)),
      ),
      getSalesUseCaseProvider.overrideWith(
        (ref) async => GetSalesUseCase(salesRepo),
      ),
      getSaleDetailsUseCaseProvider.overrideWith(
        (ref) async => GetSaleDetailsUseCase(salesRepo),
      ),
      createAndPostSaleUseCaseProvider.overrideWith(
        (ref) async => CreateAndPostSaleUseCase(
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
          commitPendingDocumentUseCase: CommitPendingDocumentUseCase(
            documentsRepo,
          ),
          clock: clock,
        ),
      ),
      updateSaleUseCaseProvider.overrideWith(
        (ref) async => UpdateSaleUseCase(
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
        ),
      ),
      reverseSaleUseCaseProvider.overrideWith(
        (ref) async => ReverseSaleUseCase(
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
        ),
      ),
      getWarehousesUseCaseProvider.overrideWith(
        (ref) async => GetWarehousesUseCase(warehousesRepo),
      ),
      getStockSummariesUseCaseProvider.overrideWith(
        (ref) async => GetStockSummariesUseCase(inventoryRepo),
      ),
    ];
  }

  group('CreateSaleScreen', () {
    testWidgets(
      'hides consumable/inactive products, pre-fills editable unit price, and updates live totals',
      (tester) async {
        await tester.pumpWidget(
          _wrapTestApp(const CreateSaleScreen(), buildOverrides()),
        );
        await tester.pumpAndSettle();

        // Open product dropdown
        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();

        expect(find.textContaining('قهوة يمنية'), findsWidgets);
        expect(find.textContaining('أكياس ورقية'), findsNothing);
        expect(find.textContaining('منتج معطل'), findsNothing);

        // Select saleable product
        await tester.tap(find.textContaining('قهوة يمنية').last);
        await tester.pumpAndSettle();

        // Pre-filled unit price 3000 * qty 1 = 3,000 ر.ي
        expect(find.text('3,000 ر.ي'), findsNWidgets(2));

        // Edit quantity to 2 and unit price to 3500 -> total 7,000 ر.ي
        final textFields = find.byType(TextFormField);
        await tester.enterText(textFields.at(0), '2');
        await tester.enterText(textFields.at(1), '3500');
        await tester.pumpAndSettle();

        expect(find.text('7,000 ر.ي'), findsNWidgets(2));
      },
    );

    testWidgets('shows validation error when submitted without product', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapTestApp(const CreateSaleScreen(), buildOverrides()),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('اعتماد الفاتورة'));
      await tester.tap(find.text('اعتماد الفاتورة'));
      await tester.pumpAndSettle();

      expect(find.text('اختر المنتج.'), findsOneWidget);
      expect(salesRepo.lastSubmittedLines, isNull);
    });

    testWidgets(
      'handles cashbox zero-opening confirmation dialog and retries with adoptZeroOpeningIfMissing: true',
      (tester) async {
        cashboxRepo.requireZeroOpeningConfirmation = true;

        await tester.pumpWidget(
          _wrapTestApp(const CreateSaleScreen(), buildOverrides()),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('قهوة يمنية').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('اعتماد الفاتورة'));
        await tester.tap(find.text('اعتماد الفاتورة'));
        await tester.pumpAndSettle();

        // Confirmation dialog appears
        expect(find.text('اعتماد الرصيد الافتتاحي للخزنة'), findsOneWidget);
        expect(
          find.text(AppErrorMessages.cashboxZeroOpeningConfirmation),
          findsOneWidget,
        );

        // Tap confirm
        await tester.tap(find.text('متابعة'));
        await tester.pumpAndSettle();

        expect(cashboxRepo.lastAdoptZeroOpening, isTrue);
        expect(salesRepo.lastSubmittedLines?.length, 1);
      },
    );
  });

  group('SalesListScreen & SaleDetailsScreen', () {
    testWidgets('SalesListScreen displays invoices and filters by search', (
      tester,
    ) async {
      salesRepo.sales = <Sale>[
        Sale(
          id: 1,
          invoiceNumber: 'INV-20261204-0001',
          occurredAt: fixedNow,
          createdByUserId: 1,
          status: SaleStatus.posted,
          total: const Money(5000),
          createdAt: fixedNow,
        ),
        Sale(
          id: 2,
          invoiceNumber: 'INV-20261204-0002',
          occurredAt: fixedNow,
          createdByUserId: 1,
          status: SaleStatus.reversed,
          total: const Money(3000),
          createdAt: fixedNow,
        ),
      ];

      await tester.pumpWidget(
        _wrapTestApp(const SalesListScreen(), buildOverrides()),
      );
      await tester.pumpAndSettle();

      expect(find.text('بيع جديد'), findsOneWidget);
      expect(find.text('INV-20261204-0001'), findsOneWidget);
      expect(find.text('INV-20261204-0002'), findsOneWidget);
      expect(find.text('5,000 ر.ي'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '0002');
      await tester.pumpAndSettle();

      expect(find.text('INV-20261204-0001'), findsNothing);
      expect(find.text('INV-20261204-0002'), findsOneWidget);
    });

    testWidgets(
      'SaleDetailsScreen displays lines and reverses sale on confirm',
      (tester) async {
        salesRepo.details = SaleDetails(
          sale: Sale(
            id: 1,
            invoiceNumber: 'INV-20261204-0001',
            occurredAt: fixedNow,
            createdByUserId: 1,
            status: SaleStatus.posted,
            total: const Money(6000),
            createdAt: fixedNow,
          ),
          lines: <SaleLine>[
            SaleLine(
              id: 1,
              saleId: 1,
              productId: 1,
              quantity: ScaledQuantity.fromInt(2),
              unitPrice: const Money(3000),
              lineTotal: const Money(6000),
              productName: 'قهوة يمنية',
              unitName: 'كيلو',
            ),
          ],
          createdByDisplayName: 'أحمد علي',
        );

        await tester.pumpWidget(
          _wrapTestApp(const SaleDetailsScreen(saleId: 1), buildOverrides()),
        );
        await tester.pumpAndSettle();

        expect(find.text('INV-20261204-0001'), findsOneWidget);
        expect(find.text('أحمد علي'), findsOneWidget);
        expect(find.text('قهوة يمنية'), findsOneWidget);
        expect(find.text('6,000 ر.ي'), findsNWidgets(2));

        await tester.ensureVisible(find.text('عكس الفاتورة'));
        await tester.tap(find.text('عكس الفاتورة'));
        await tester.pumpAndSettle();

        // Confirm in dialog
        await tester.tap(find.text('عكس الفاتورة').last);
        await tester.pumpAndSettle();

        expect(salesRepo.lastReversedSaleId, 1);
      },
    );

    testWidgets(
      'SalesListScreen displays linked warehouse badge and available saleable quantities strip',
      (tester) async {
        warehousesRepo.warehouses = <Warehouse>[
          Warehouse(
            id: 2,
            name: 'فرع عدن',
            isDefault: false,
            isActive: true,
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
        ];

        await tester.pumpWidget(
          _wrapTestApp(const SalesListScreen(), <dynamic>[
            ...buildOverrides(),
            salesWarehouseIdProvider.overrideWith((ref) async => 2),
          ]),
        );
        await tester.pumpAndSettle();

        expect(find.text('المخزن المرتبط: فرع عدن'), findsOneWidget);
        expect(
          find.byKey(const Key('sales_available_quantities_strip')),
          findsOneWidget,
        );
        expect(find.text('قهوة يمنية • 7 كيلو'), findsOneWidget);
        // Consumable product is excluded from sales available quantities strip.
        expect(find.textContaining('أكياس ورقية'), findsNothing);
      },
    );

    testWidgets(
      'CreateSaleScreen uses centralWorkingDateProvider and displays remaining warehouse stock per line',
      (tester) async {
        final centralDate = DateTime(2026, 12, 10);
        warehousesRepo.warehouses = <Warehouse>[
          Warehouse(
            id: 2,
            name: 'فرع عدن',
            isDefault: false,
            isActive: true,
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
        ];

        await tester.pumpWidget(
          _wrapTestApp(const CreateSaleScreen(), <dynamic>[
            ...buildOverrides(),
            salesWarehouseIdProvider.overrideWith((ref) async => 2),
            centralWorkingDateProvider.overrideWith(
              () => _FixedWorkingDateNotifier(centralDate),
            ),
            enableOperationDateReminderProvider.overrideWith(
              (ref) async => true,
            ),
          ]),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(IsoDate.formatDate(centralDate)),
          findsWidgets,
        );
        expect(find.text('مخزن البيع: فرع عدن'), findsOneWidget);

        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('قهوة يمنية').last);
        await tester.pumpAndSettle();

        expect(
          find.textContaining('المتوفر في فرع عدن: 7 كيلو'),
          findsOneWidget,
        );
        expect(
          find.textContaining('المتبقي بعد البيع: 6 كيلو'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SaleDetailsScreen shows warehouse and navigates to CreateSaleScreen edit mode to save changes',
      (tester) async {
        warehousesRepo.warehouses = <Warehouse>[
          Warehouse(
            id: 2,
            name: 'فرع عدن',
            isDefault: false,
            isActive: true,
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
        ];

        salesRepo.details = SaleDetails(
          sale: Sale(
            id: 1,
            invoiceNumber: 'INV-20261204-0001',
            warehouseId: 2,
            warehouseName: 'فرع عدن',
            occurredAt: fixedNow,
            createdByUserId: 1,
            status: SaleStatus.posted,
            total: const Money(6000),
            createdAt: fixedNow,
          ),
          lines: <SaleLine>[
            SaleLine(
              id: 1,
              saleId: 1,
              productId: 1,
              quantity: ScaledQuantity.fromInt(2),
              unitPrice: const Money(3000),
              lineTotal: const Money(6000),
              productName: 'قهوة يمنية',
              unitName: 'كيلو',
            ),
          ],
          warehouseName: 'فرع عدن',
          createdByDisplayName: 'أحمد علي',
        );

        await tester.pumpWidget(
          _wrapTestApp(const SaleDetailsScreen(saleId: 1), <dynamic>[
            ...buildOverrides(),
            enableOperationDateReminderProvider.overrideWith(
              (ref) async => true,
            ),
          ]),
        );
        await tester.pumpAndSettle();

        expect(find.text('فرع عدن'), findsOneWidget);
        expect(find.text('تعديل الفاتورة'), findsOneWidget);

        await tester.ensureVisible(find.text('تعديل الفاتورة'));
        await tester.tap(find.text('تعديل الفاتورة'));
        await tester.pumpAndSettle();

        expect(find.text('تعديل فاتورة بيع'), findsOneWidget);
        expect(find.text('حفظ التعديلات'), findsOneWidget);

        // In edit mode for warehouse 2, effective available = 7 + 2 = 9.
        expect(
          find.textContaining('المتوفر في فرع عدن: 9 كيلو'),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('حفظ التعديلات'));
        await tester.tap(find.text('حفظ التعديلات'));
        await tester.pumpAndSettle();

        expect(salesRepo.lastUpdatedSaleId, 1);
        expect(salesRepo.lastSubmittedWarehouseId, 2);
      },
    );
  });
}
