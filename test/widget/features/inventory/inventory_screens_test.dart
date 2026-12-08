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
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/inventory_repository.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/inventory_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_issue_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_ledger_screen.dart';
import 'package:stock_sales_management_system/features/inventory/presentation/screens/stock_receipt_screen.dart';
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
    TransactionContext? tx,
  }) async {
    return summaries.firstWhere((s) => s.productId == productId).currentBalance;
  }

  @override
  Future<bool> hasOpeningBalance(
    int productId, {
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

  @override
  Future<StockMovement> postReceipt({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final idx = summaries.indexWhere((s) => s.productId == productId);
    final summary = summaries[idx];
    if (!summary.hasOpeningBalance && !adoptZeroOpeningIfMissing) {
      throw ZeroOpeningConfirmationRequiredFailure(
        target: OpeningBalanceTarget.product,
        productId: productId,
        productName: summary.productName,
      );
    }

    final newBalance = summary.currentBalance + quantity;
    summaries[idx] = summary.copyWith(
      hasOpeningBalance: true,
      currentBalance: newBalance,
      isLowStock:
          summary.lowStockThreshold != null &&
          newBalance <= summary.lowStockThreshold!,
    );

    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.receipt,
      direction: MovementDirection.inDirection,
      occurredAt: occurredAt,
      description: description,
      documentNumber: documentNumber,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
      lines: <StockMovementLine>[
        StockMovementLine(
          id: 1,
          movementId: id,
          productId: productId,
          quantity: quantity,
          productName: summary.productName,
          unitName: summary.unitName,
        ),
      ],
    );
  }

  @override
  Future<StockMovement> postIssue({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final idx = summaries.indexWhere((s) => s.productId == productId);
    final summary = summaries[idx];
    if (summary.currentBalance < quantity) {
      throw InsufficientStockFailure(
        productId: productId,
        productName: summary.productName,
        availableQuantity: summary.currentBalance,
        requestedQuantity: quantity,
      );
    }

    final newBalance = summary.currentBalance - quantity;
    summaries[idx] = summary.copyWith(currentBalance: newBalance);
    final id = _nextMovementId++;
    return StockMovement(
      id: id,
      movementType: StockMovementType.issue,
      direction: MovementDirection.outDirection,
      occurredAt: occurredAt,
      createdByUserId: createdByUserId ?? 1,
      status: LedgerStatus.posted,
      createdAt: occurredAt,
    );
  }

  @override
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    String? description,
    required int createdByUserId,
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

Widget _wrapScreen({
  required Widget child,
  required _FakeInventoryRepository repo,
  required _InMemoryDocumentStorage storage,
}) {
  return ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(
        _FixedClock(DateTime(2026, 12, 4, 12, 0)),
      ),
      inventoryRepositoryProvider.overrideWith((_) async => repo),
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
  });
}
