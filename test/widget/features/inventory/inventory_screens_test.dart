import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_storage_contract.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_preview_dialog.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/ledger_status.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_ledger_entry.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_line_input.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/warehouses_repository.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_issue_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_ledger_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_movement_details_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_receipt_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_transfer_screen.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

Uint8List _syntheticPng() {
  final image = img.Image(width: 24, height: 24, numChannels: 3);
  for (final pxl in image) {
    pxl
      ..r = 37
      ..g = 99
      ..b = 235;
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _InMemoryDocumentStorage implements DocumentStorageContract {
  final Map<String, Uint8List> files = <String, Uint8List>{};

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      'documents/2026/12/sample.jpg';

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async => targetRelativePath ?? allocateRelativeDocumentPath();

  @override
  Future<void> deleteTempDocument(String tempFilePath) async {}

  @override
  Future<void> deleteCommittedDocument(String relativePath) async {
    files.remove(relativePath);
  }

  @override
  Future<bool> documentExists(String pathOrRelativePath) async =>
      files.containsKey(pathOrRelativePath);

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) async =>
      files[pathOrRelativePath];

  @override
  String resolveAbsolutePath(String relativePath) => '/memory/$relativePath';

  @override
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  }) async => '/tmp/sample.$extension';
}

class _FakeInventoryRepository implements InventoryRepository {
  final List<ProductStockSummary> summaries = <ProductStockSummary>[
    const ProductStockSummary(
      productId: 1,
      productName: 'سكر أبيض',
      productType: ProductType.saleable,
      unitName: 'كيس',
      currentBalance: ScaledQuantity(3000),
      lowStockThreshold: ScaledQuantity(5000),
      hasOpeningBalance: true,
      isLowStock: true,
      isActive: true,
    ),
    const ProductStockSummary(
      productId: 2,
      productName: 'أكياس تغليف',
      productType: ProductType.consumable,
      unitName: 'حبة',
      currentBalance: ScaledQuantity.zero,
      lowStockThreshold: null,
      hasOpeningBalance: false,
      isLowStock: false,
      isActive: true,
    ),
  ];

  final List<StockLedgerEntry> ledgerEntries = <StockLedgerEntry>[];
  bool receiptDocRequired = false;
  int _nextMovementId = 10;

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    final q = (searchQuery ?? '').trim().toLowerCase();
    return summaries
        .where((s) {
          if (activeOnly && !s.isActive) return false;
          if (q.isNotEmpty && !s.productName.toLowerCase().contains(q)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    return summaries.firstWhere((s) => s.productId == productId).currentBalance;
  }

  @override
  Future<bool> hasOpeningBalance(
    int productId, {
    int warehouseId = 1,
    TransactionContext? tx,
  }) async {
    return summaries
        .firstWhere((s) => s.productId == productId)
        .hasOpeningBalance;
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
    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.opening,
      direction: MovementDirection.inDirection,
      occurredAt: occurredAt,
      description: description,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  List<StockMovementLineInput>? lastPostReceiptLines;
  DateTime? lastOccurredAt;
  int? lastTransferSourceId;
  int? lastTransferTargetId;
  List<StockMovementLineInput>? lastTransferLines;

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
    lastPostReceiptLines = lines;
    lastOccurredAt = occurredAt;
    final effectiveLines =
        lines ??
        <StockMovementLineInput>[
          StockMovementLineInput(productId: productId!, quantity: quantity!),
        ];
    for (final line in effectiveLines) {
      final idx = summaries.indexWhere((s) => s.productId == line.productId);
      final summary = summaries[idx];
      if (!summary.hasOpeningBalance && !adoptZeroOpeningIfMissing) {
        throw ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.product,
          productId: line.productId,
          productName: summary.productName,
        );
      }
      final newBalance = summary.currentBalance + line.quantity;
      summaries[idx] = summary.copyWith(
        hasOpeningBalance: true,
        currentBalance: newBalance,
        isLowStock:
            summary.lowStockThreshold != null &&
            newBalance <= summary.lowStockThreshold!,
      );
    }

    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.receipt,
      direction: MovementDirection.inDirection,
      occurredAt: occurredAt,
      warehouseId: warehouseId,
      description: description,
      documentNumber: documentNumber,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
      lines: effectiveLines
          .asMap()
          .entries
          .map((e) {
            final s = summaries.firstWhere(
              (item) => item.productId == e.value.productId,
            );
            return StockMovementLine(
              id: e.key + 1,
              movementId: id,
              productId: e.value.productId,
              quantity: e.value.quantity,
              productName: s.productName,
              unitName: s.unitName,
            );
          })
          .toList(growable: false),
    );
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
    final targetProductId = productId ?? lines!.first.productId;
    final targetQty = quantity ?? lines!.first.quantity;
    final idx = summaries.indexWhere((s) => s.productId == targetProductId);
    final summary = summaries[idx];
    if (summary.currentBalance < targetQty) {
      throw InsufficientStockFailure(
        productId: targetProductId,
        productName: summary.productName,
        availableQuantity: summary.currentBalance,
        requestedQuantity: targetQty,
      );
    }

    final newBalance = summary.currentBalance - targetQty;
    summaries[idx] = summary.copyWith(currentBalance: newBalance);
    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.issue,
      direction: MovementDirection.outDirection,
      occurredAt: occurredAt,
      warehouseId: warehouseId,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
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
    lastTransferSourceId = sourceWarehouseId;
    lastTransferTargetId = targetWarehouseId;
    lastTransferLines = lines;
    lastOccurredAt = occurredAt;
    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.transfer,
      direction: MovementDirection.outDirection,
      occurredAt: occurredAt,
      warehouseId: sourceWarehouseId,
      targetWarehouseId: targetWarehouseId,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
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
    final idx = ledgerEntries.indexWhere((e) => e.id == movementId);
    if (idx == -1) throw const NotFoundFailure();
    final original = ledgerEntries[idx];
    final updatedLines = lines
        .asMap()
        .entries
        .map(
          (entry) => StockMovementLine(
            id: entry.key + 1,
            movementId: movementId,
            productId: entry.value.productId,
            quantity: entry.value.quantity,
            productName: summaries
                .firstWhere((s) => s.productId == entry.value.productId)
                .productName,
            unitName: summaries
                .firstWhere((s) => s.productId == entry.value.productId)
                .unitName,
          ),
        )
        .toList(growable: false);
    ledgerEntries[idx] = original.copyWith(
      warehouseId: warehouseId,
      targetWarehouseId: targetWarehouseId,
      occurredAt: occurredAt,
      description: description,
      documentNumber: documentNumber,
      lines: updatedLines,
    );
    return StockMovement(
      id: movementId,
      movementType: original.movementType,
      direction: original.direction,
      occurredAt: occurredAt,
      warehouseId: warehouseId,
      targetWarehouseId: targetWarehouseId,
      description: description,
      documentNumber: documentNumber,
      createdByUserId: original.createdByUserId,
      status: original.status,
      createdAt: original.createdAt,
      lines: updatedLines,
    );
  }

  @override
  Future<StockLedgerEntry?> getMovementDetails(
    int movementId, {
    TransactionContext? tx,
  }) async {
    for (final entry in ledgerEntries) {
      if (entry.id == movementId) return entry;
    }
    return null;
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
  }) => throw UnimplementedError();

  @override
  Future<StockMovement> updateSaleStockMovement({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    required int warehouseId,
    String? description,
    required TransactionContext tx,
  }) => throw UnimplementedError();

  @override
  Future<StockMovement> reverseMovement({
    required int movementId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final idx = ledgerEntries.indexWhere((e) => e.id == movementId);
    if (idx == -1) throw const NotFoundFailure();
    final original = ledgerEntries[idx];
    final correctionId = _nextMovementId++;
    ledgerEntries[idx] = original.copyWith(
      status: LedgerStatus.reversed,
      reversedByMovementId: correctionId,
    );
    ledgerEntries.insert(
      0,
      StockLedgerEntry(
        id: correctionId,
        movementType: StockMovementType.correction,
        direction: original.direction.opposite,
        occurredAt: occurredAt,
        createdByUserId: createdByUserId ?? 1,
        createdByDisplayName: 'المستخدم الرئيسي',
        status: LedgerStatus.posted,
        createdAt: occurredAt,
        reversedId: original.id,
        description: reason ?? 'عكس حركة #${original.id}',
        lines: original.lines,
      ),
    );
    return StockMovement(
      id: correctionId,
      movementType: StockMovementType.correction,
      direction: original.direction.opposite,
      occurredAt: occurredAt,
      reversedId: original.id,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<StockMovement> reverseSaleStockMovement({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) => throw UnimplementedError();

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
    return ledgerEntries
        .where((e) {
          if (productId != null &&
              !e.lines.any((l) => l.productId == productId)) {
            return false;
          }
          if (warehouseId != null &&
              e.warehouseId != warehouseId &&
              e.targetWarehouseId != warehouseId) {
            return false;
          }
          if (type != null && e.movementType != type) return false;
          return true;
        })
        .toList(growable: false);
  }

  @override
  Future<bool> isReceiptDocumentRequired({TransactionContext? tx}) async {
    return receiptDocRequired;
  }

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) async => 1;
}

class _FakeWarehousesRepository implements WarehousesRepository {
  final List<Warehouse> warehouses = <Warehouse>[
    Warehouse(
      id: 1,
      name: 'المخزن الرئيسي',
      isDefault: true,
      isActive: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
  ];

  int _nextId = 2;

  @override
  Future<Warehouse> createWarehouse({
    required String name,
    required DateTime createdAt,
    TransactionContext? tx,
  }) async {
    final created = Warehouse(
      id: _nextId++,
      name: name,
      isDefault: false,
      isActive: true,
      createdAt: createdAt,
      updatedAt: createdAt,
    );
    warehouses.add(created);
    return created;
  }

  @override
  Future<Warehouse?> getWarehouseById(
    int warehouseId, {
    TransactionContext? tx,
  }) async {
    for (final w in warehouses) {
      if (w.id == warehouseId) return w;
    }
    return null;
  }

  @override
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  }) async {
    if (isActive == null) return List<Warehouse>.unmodifiable(warehouses);
    return warehouses
        .where((w) => w.isActive == isActive)
        .toList(growable: false);
  }

  @override
  Future<Warehouse> renameWarehouse({
    required int id,
    required String name,
    required DateTime updatedAt,
    TransactionContext? tx,
  }) async {
    final idx = warehouses.indexWhere((w) => w.id == id);
    if (idx == -1) throw const NotFoundFailure();
    final updated = warehouses[idx].copyWith(name: name, updatedAt: updatedAt);
    warehouses[idx] = updated;
    return updated;
  }
}

Widget _wrapScreen({
  required Widget child,
  required _FakeInventoryRepository repo,
  required _InMemoryDocumentStorage storage,
  _FakeWarehousesRepository? warehousesRepo,
}) {
  return ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(
        _FixedClock(DateTime(2026, 12, 4, 12, 0)),
      ),
      inventoryRepositoryProvider.overrideWith((_) async => repo),
      warehousesRepositoryProvider.overrideWith(
        (_) async => warehousesRepo ?? _FakeWarehousesRepository(),
      ),
      documentStorageProvider.overrideWith((_) async => storage),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  late _FakeInventoryRepository repo;
  late _InMemoryDocumentStorage storage;

  setUp(() {
    repo = _FakeInventoryRepository();
    storage = _InMemoryDocumentStorage();
  });

  group('InventoryScreen widget tests', () {
    testWidgets(
      'displays saleable and consumable balances, low-stock badge, action buttons, and searches by name',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            child: const InventoryScreen(),
            repo: repo,
            storage: storage,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(InventoryScreen))),
          TextDirection.rtl,
        );

        // Action buttons all present.
        expect(find.text('رصيد افتتاحي'), findsOneWidget);
        expect(find.text('توريد'), findsOneWidget);
        expect(find.text('تصريف'), findsOneWidget);
        expect(find.text('سجل الحركات'), findsOneWidget);

        // Both products visible with derived balances and low-stock badge.
        expect(find.text('سكر أبيض'), findsOneWidget);
        expect(find.text('3 كيس'), findsOneWidget);
        expect(find.text('مخزون منخفض'), findsOneWidget);
        expect(find.text('أكياس تغليف'), findsOneWidget);
        expect(find.text('بدون رصيد افتتاحي'), findsOneWidget);

        // Search filters products.
        await tester.enterText(
          find.byKey(const Key('inventory_search_field')),
          'أكياس',
        );
        await tester.pumpAndSettle();

        expect(find.text('أكياس تغليف'), findsOneWidget);
        expect(find.text('سكر أبيض'), findsNothing);
      },
    );
  });

  group('StockReceiptScreen widget tests', () {
    testWidgets(
      'shows ConfirmActionDialog on ZeroOpeningConfirmationRequiredFailure and adopts zero opening on confirm',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            child: const StockReceiptScreen(initialProductId: 2),
            repo: repo,
            storage: storage,
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('receipt_quantity_field')),
            matching: find.byType(TextFormField),
          ),
          '12',
        );

        final scrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('حفظ التوريد'),
          200,
          scrollable: scrollable,
        );
        await tester.ensureVisible(find.text('حفظ التوريد'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ التوريد'));
        await tester.pumpAndSettle();

        // Confirmation dialog displays canonical zero-opening message.
        expect(find.byType(ConfirmActionDialog), findsOneWidget);
        expect(
          find.text(AppErrorMessages.productZeroOpeningConfirmation),
          findsOneWidget,
        );

        await tester.tap(find.text('متابعة واعتماد'));
        await tester.pumpAndSettle();

        // Balance updated and opening adopted.
        expect(repo.summaries[1].hasOpeningBalance, isTrue);
        expect(repo.summaries[1].currentBalance, const ScaledQuantity(12000));
      },
    );
  });

  group('StockIssueScreen widget tests', () {
    testWidgets(
      'displays available balance and shows error when issuing more than available',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            child: const StockIssueScreen(initialProductId: 1),
            repo: repo,
            storage: storage,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('الرصيد المتاح: 3 كيس'), findsWidgets);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('issue_quantity_field')),
            matching: find.byType(TextFormField),
          ),
          '5',
        );

        final scrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('حفظ التصريف'),
          200,
          scrollable: scrollable,
        );
        await tester.ensureVisible(find.text('حفظ التصريف'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ التصريف'));
        await tester.pumpAndSettle();

        expect(find.text(AppErrorMessages.insufficientStock), findsOneWidget);
      },
    );
  });

  group('StockLedgerScreen widget tests', () {
    testWidgets(
      'renders semantic badges, user display name, document preview modal, and reversal confirmation flow',
      (tester) async {
        storage.files['documents/2026/12/sample.jpg'] = _syntheticPng();
        repo.ledgerEntries.add(
          StockLedgerEntry(
            id: 1,
            movementType: StockMovementType.receipt,
            direction: MovementDirection.inDirection,
            occurredAt: DateTime(2026, 12, 4, 10, 30),
            createdByUserId: 1,
            createdByDisplayName: 'أحمد علي',
            status: LedgerStatus.posted,
            createdAt: DateTime(2026, 12, 4, 10, 30),
            lines: const <StockMovementLine>[
              StockMovementLine(
                id: 1,
                movementId: 1,
                productId: 1,
                quantity: ScaledQuantity(3000),
                productName: 'سكر أبيض',
                unitName: 'كيس',
              ),
            ],
            attachment: DocumentAttachment(
              id: 1,
              sourceType: DocumentSourceType.stockMovement,
              sourceId: 1,
              documentType: DocumentType.receiptSlip,
              relativePath: 'documents/2026/12/sample.jpg',
              originalFileName: 'receipt.jpg',
              createdAt: DateTime(2026, 12, 4, 10, 30),
            ),
          ),
        );

        await tester.pumpWidget(
          _wrapScreen(
            child: const StockLedgerScreen(),
            repo: repo,
            storage: storage,
          ),
        );
        await tester.pumpAndSettle();

        // Semantic badges, direction, user, and document preview.
        expect(find.text('توريد'), findsWidgets);
        expect(find.text('كمية داخلة'), findsOneWidget);
        expect(find.text('معتمدة'), findsOneWidget);
        expect(find.text('المستخدم: أحمد علي'), findsOneWidget);
        expect(find.text('سكر أبيض'), findsOneWidget);
        expect(find.text('3 كيس'), findsOneWidget);
        expect(find.text('receipt.jpg'), findsOneWidget);

        // Open attached document preview modal.
        await tester.tap(find.text('معاينة'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsOneWidget);
        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();

        // Trigger reversal confirmation dialog and confirm.
        await tester.ensureVisible(find.text('عكس الحركة'));
        await tester.tap(find.text('عكس الحركة'));
        await tester.pumpAndSettle();
        expect(find.byType(ConfirmActionDialog), findsOneWidget);

        await tester.tap(find.widgetWithText(DangerButton, 'عكس الحركة'));
        await tester.pumpAndSettle();

        // Correction entry now rendered with outgoing semantic badge.
        expect(find.text('كمية خارجة'), findsOneWidget);
        expect(find.text('معكوسة'), findsOneWidget);
      },
    );

    testWidgets(
      'displays top available quantities strip, creates warehouse, and opens movement details screen on tap',
      (tester) async {
        final warehousesRepo = _FakeWarehousesRepository();
        await warehousesRepo.createWarehouse(
          name: 'مخزن الفرع',
          createdAt: DateTime(2026),
        );
        repo.ledgerEntries.add(
          StockLedgerEntry(
            id: 55,
            movementType: StockMovementType.receipt,
            direction: MovementDirection.inDirection,
            occurredAt: DateTime(2026, 12, 4, 10, 30),
            warehouseId: 1,
            warehouseName: 'المخزن الرئيسي',
            createdByUserId: 1,
            createdByDisplayName: 'أحمد علي',
            status: LedgerStatus.posted,
            createdAt: DateTime(2026, 12, 4, 10, 30),
            description: 'توريد صباحي',
            lines: const <StockMovementLine>[
              StockMovementLine(
                id: 1,
                movementId: 55,
                productId: 1,
                quantity: ScaledQuantity(3000),
                productName: 'سكر أبيض',
                unitName: 'كيس',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          _wrapScreen(
            child: const InventoryScreen(),
            repo: repo,
            storage: storage,
            warehousesRepo: warehousesRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('inventory_available_quantities_strip')),
          findsOneWidget,
        );
        expect(find.text('تحويل مخزني'), findsOneWidget);

        // Open ledger and tap the movement card to open details screen.
        await tester.tap(find.text('سجل الحركات'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('توريد صباحي'));
        await tester.pumpAndSettle();

        expect(find.byType(StockMovementDetailsScreen), findsOneWidget);
        expect(find.text('تعديل العملية'), findsOneWidget);
      },
    );

    testWidgets(
      'StockReceiptScreen supports multi-product lines and central working date default',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              clockProvider.overrideWithValue(
                _FixedClock(DateTime(2026, 12, 4, 12, 0)),
              ),
              inventoryRepositoryProvider.overrideWith((_) async => repo),
              warehousesRepositoryProvider.overrideWith(
                (_) async => _FakeWarehousesRepository(),
              ),
              documentStorageProvider.overrideWith((_) async => storage),
              centralWorkingDateProvider.overrideWith(
                () => _FixedWorkingDateNotifier(DateTime(2026, 12, 1)),
              ),
            ],
            child: MaterialApp(
              locale: const Locale('ar'),
              supportedLocales: const <Locale>[Locale('ar')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: AppTheme.light,
              home: const Directionality(
                textDirection: TextDirection.rtl,
                child: StockReceiptScreen(initialProductId: 1),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('2026-12-01'), findsWidgets);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('receipt_quantity_field')),
            matching: find.byType(TextFormField),
          ),
          '4',
        );

        final scrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;

        // Add 2nd product line and pick product 2.
        await tester.scrollUntilVisible(
          find.text('إضافة صنف آخر'),
          150,
          scrollable: scrollable,
        );
        await tester.tap(find.text('إضافة صنف آخر'));
        await tester.pumpAndSettle();
        expect(find.text('صنف #2'), findsOneWidget);

        await tester.ensureVisible(
          find
              .byKey(const Key('stock_product_picker_tap'), skipOffstage: false)
              .last,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('stock_product_picker_tap')).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('أكياس تغليف').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('line_qty_1')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('line_qty_1')),
            matching: find.byType(TextFormField),
          ),
          '7',
        );

        await tester.scrollUntilVisible(
          find.text('حفظ التوريد'),
          200,
          scrollable: scrollable,
        );
        await tester.drag(scrollable, const Offset(0, -80));
        await tester.pumpAndSettle();
        await tester.tap(find.text('حفظ التوريد'));
        await tester.pumpAndSettle();

        // Confirm zero-opening dialog for product 2.
        expect(find.byType(ConfirmActionDialog), findsOneWidget);
        await tester.tap(find.text('متابعة واعتماد'));
        await tester.pumpAndSettle();

        expect(repo.lastPostReceiptLines, hasLength(2));
        expect(repo.lastOccurredAt!.year, 2026);
        expect(repo.lastOccurredAt!.month, 12);
        expect(repo.lastOccurredAt!.day, 1);
      },
    );

    testWidgets(
      'StockTransferScreen posts transfer between distinct warehouses',
      (tester) async {
        final warehousesRepo = _FakeWarehousesRepository();
        await warehousesRepo.createWarehouse(
          name: 'مخزن الفرع',
          createdAt: DateTime(2026),
        );

        await tester.pumpWidget(
          _wrapScreen(
            child: const StockTransferScreen(),
            repo: repo,
            storage: storage,
            warehousesRepo: warehousesRepo,
          ),
        );
        await tester.pumpAndSettle();

        final scrollable = find
            .descendant(
              of: find.byType(Form),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('اختر المنتج بالاسم').first,
          150,
          scrollable: scrollable,
        );
        await tester.tap(find.text('اختر المنتج بالاسم').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('سكر أبيض').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('line_qty_0')),
            matching: find.byType(TextFormField),
          ),
          '2',
        );

        await tester.scrollUntilVisible(
          find.text('اعتماد التحويل المخزني'),
          200,
          scrollable: scrollable,
        );
        await tester.tap(find.text('اعتماد التحويل المخزني'));
        await tester.pumpAndSettle();

        expect(repo.lastTransferSourceId, 1);
        expect(repo.lastTransferTargetId, 2);
        expect(repo.lastTransferLines, hasLength(1));
      },
    );

    testWidgets(
      'add warehouse dialog cancels cleanly via button and barrier tap without assertion errors',
      (tester) async {
        await tester.pumpWidget(
          _wrapScreen(
            child: const InventoryScreen(),
            repo: repo,
            storage: storage,
          ),
        );
        await tester.pumpAndSettle();

        // Dismiss via cancel button.
        await tester.tap(find.byKey(const Key('add_warehouse_button')));
        await tester.pumpAndSettle();
        expect(find.text('إضافة مخزن جديد'), findsOneWidget);

        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();
        expect(find.text('إضافة مخزن جديد'), findsNothing);
        expect(tester.takeException(), isNull);

        // Dismiss by tapping outside the modal dialog barrier.
        await tester.tap(find.byKey(const Key('add_warehouse_button')));
        await tester.pumpAndSettle();
        expect(find.text('إضافة مخزن جديد'), findsOneWidget);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('إضافة مخزن جديد'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

class _FixedWorkingDateNotifier extends CentralWorkingDateNotifier {
  _FixedWorkingDateNotifier(this._fixed);

  final DateTime _fixed;

  @override
  DateTime build() => _fixed;
}
