import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v2.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/ledger_status.dart';
import '../../domain/entities/movement_direction.dart';
import '../../domain/entities/product_stock_summary.dart';
import '../../domain/entities/sale_stock_deduction_line.dart';
import '../../domain/entities/stock_ledger_entry.dart';
import '../../domain/entities/stock_movement.dart';
import '../../domain/entities/stock_movement_line.dart';
import '../../domain/entities/stock_movement_line_input.dart';
import '../../domain/entities/stock_movement_type.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../datasources/inventory_dao.dart';

/// SQLite-backed implementation of [InventoryRepository].
class InventoryRepositoryImpl implements InventoryRepository {
  const InventoryRepositoryImpl({
    required this._dao,
    required this._transactionRunner,
    required this._commitPendingDocumentUseCase,
    required this._documentsRepository,
    this._clock = const SystemClock(),
  });

  final InventoryDao _dao;
  final TransactionRunner _transactionRunner;
  final CommitPendingDocumentUseCase _commitPendingDocumentUseCase;
  final DocumentsRepository _documentsRepository;
  final Clock _clock;

  Future<T> _runInTx<T>(
    TransactionContext? tx,
    Future<T> Function(TransactionContext activeTx) action,
  ) {
    if (tx != null) {
      return action(tx);
    }
    return _transactionRunner.runInTransaction(action);
  }

  @override
  Future<List<ProductStockSummary>> getStockSummaries({
    String? searchQuery,
    bool activeOnly = true,
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    final rows = await _dao.queryStockSummaries(
      searchQuery: searchQuery,
      activeOnly: activeOnly,
      warehouseId: warehouseId,
      tx: tx,
    );
    return rows.map(_mapSummaryRow).toList(growable: false);
  }

  @override
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    int? warehouseId,
    TransactionContext? tx,
  }) async {
    await _requireProduct(productId, tx: tx, requireActive: false);
    final rawBalance = await _dao.queryProductBalance(
      productId,
      warehouseId: warehouseId,
      tx: tx,
    );
    return ScaledQuantity(rawBalance);
  }

  @override
  Future<bool> hasOpeningBalance(
    int productId, {
    int warehouseId = DatabaseSchemaV2.defaultWarehouseId,
    TransactionContext? tx,
  }) async {
    await _requireProduct(productId, tx: tx, requireActive: false);
    return _dao.hasOpeningMovement(productId, warehouseId: warehouseId, tx: tx);
  }

  @override
  Future<StockMovement> postOpeningBalance({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    int warehouseId = DatabaseSchemaV2.defaultWarehouseId,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (quantity.isNegative) {
      throw const InvalidQuantityFailure(
        message: AppErrorMessages.quantityMustBeNonNegative,
      );
    }

    return _runInTx(tx, (activeTx) async {
      await _requireWarehouse(warehouseId, tx: activeTx);
      await _requireNonVariantProduct(productId, tx: activeTx);
      await _requireProduct(productId, tx: activeTx, requireActive: true);
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);

      final alreadyOpened = await _dao.hasOpeningMovement(
        productId,
        warehouseId: warehouseId,
        tx: activeTx,
      );
      if (alreadyOpened) {
        throw DuplicateOpeningBalanceFailure(
          target: OpeningBalanceTarget.product,
          productId: productId,
        );
      }

      final movementId = await _insertMultiLineMovement(
        movementType: StockMovementType.opening,
        direction: MovementDirection.inDirection,
        warehouseId: warehouseId,
        lines: <StockMovementLineInput>[
          StockMovementLineInput(productId: productId, quantity: quantity),
        ],
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: null,
        createdByUserId: userId,
        tx: activeTx,
      );
      return _loadMovementById(movementId, tx: activeTx);
    });
  }

  @override
  Future<StockMovement> postReceipt({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = DatabaseSchemaV2.defaultWarehouseId,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    final resolvedLines = _resolvePositiveLines(
      productId: productId,
      quantity: quantity,
      lines: lines,
    );
    final resolvedDrafts = _mergeDrafts(
      single: documentDraft,
      multiple: documentDrafts,
    );

    return _runInTx(tx, (activeTx) async {
      await _requireWarehouse(warehouseId, tx: activeTx);
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);

      final isDocRequired = await isReceiptDocumentRequired(tx: activeTx);
      if (isDocRequired && resolvedDrafts.isEmpty) {
        throw const ValidationFailure(
          message: 'إرفاق صورة مستند التوريد مطلوب حسب إعدادات التطبيق.',
          code: 'receipt_document_required',
        );
      }

      final productNames = <int, String>{};
      for (final line in resolvedLines) {
        await _requireNonVariantProduct(line.productId, tx: activeTx);
        final product = await _requireProduct(
          line.productId,
          tx: activeTx,
          requireActive: true,
        );
        productNames[line.productId] = product.name;
      }

      await _ensureOpeningBalancesForWarehouse(
        warehouseId: warehouseId,
        productNamesById: productNames,
        occurredAt: occurredAt,
        createdByUserId: userId,
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        tx: activeTx,
      );

      final receiptId = await _insertMultiLineMovement(
        movementType: StockMovementType.receipt,
        direction: MovementDirection.inDirection,
        warehouseId: warehouseId,
        lines: resolvedLines,
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: _normalizeOptionalText(documentNumber),
        createdByUserId: userId,
        tx: activeTx,
      );

      await _commitDocumentDrafts(
        sourceId: receiptId,
        drafts: resolvedDrafts,
        tx: activeTx,
      );

      return _loadMovementById(receiptId, tx: activeTx);
    });
  }

  @override
  Future<StockMovement> postIssue({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
    required DateTime occurredAt,
    int warehouseId = DatabaseSchemaV2.defaultWarehouseId,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    final resolvedLines = _resolvePositiveLines(
      productId: productId,
      quantity: quantity,
      lines: lines,
    );
    final resolvedDrafts = _mergeDrafts(
      single: documentDraft,
      multiple: documentDrafts,
    );

    return _runInTx(tx, (activeTx) async {
      await _requireWarehouse(warehouseId, tx: activeTx);
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);
      final effectiveLines = await _resolveMovementVariantLines(
        resolvedLines,
        tx: activeTx,
      );

      await _verifyOutboundLinesAvailability(
        warehouseId: warehouseId,
        lines: effectiveLines,
        tx: activeTx,
      );

      final issueId = await _insertMultiLineMovement(
        movementType: StockMovementType.issue,
        direction: MovementDirection.outDirection,
        warehouseId: warehouseId,
        lines: effectiveLines,
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: _normalizeOptionalText(documentNumber),
        createdByUserId: userId,
        tx: activeTx,
      );

      await _commitDocumentDrafts(
        sourceId: issueId,
        drafts: resolvedDrafts,
        tx: activeTx,
      );

      return _loadMovementById(issueId, tx: activeTx);
    });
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
  }) {
    if (sourceWarehouseId == targetWarehouseId) {
      throw const ValidationFailure(
        message: 'يجب اختيار مخزن مصدر ومخزن وجهة مختلفين.',
        code: 'same_warehouse_transfer',
      );
    }
    final resolvedLines = _resolvePositiveLines(lines: lines);

    return _runInTx(tx, (activeTx) async {
      await _requireWarehouse(sourceWarehouseId, tx: activeTx);
      await _requireWarehouse(targetWarehouseId, tx: activeTx);
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);
      for (final line in resolvedLines) {
        await _requireNonVariantProduct(line.productId, tx: activeTx);
      }

      final productNames = await _verifyOutboundLinesAvailability(
        warehouseId: sourceWarehouseId,
        lines: resolvedLines,
        tx: activeTx,
      );

      // Ensure zero opening exists in target warehouse for transferred items
      // without blocking automated callers.
      await _ensureOpeningBalancesForWarehouse(
        warehouseId: targetWarehouseId,
        productNamesById: productNames,
        occurredAt: occurredAt,
        createdByUserId: userId,
        adoptZeroOpeningIfMissing: true,
        tx: activeTx,
      );

      final transferId = await _insertMultiLineMovement(
        movementType: StockMovementType.transfer,
        direction: MovementDirection.outDirection,
        warehouseId: sourceWarehouseId,
        targetWarehouseId: targetWarehouseId,
        lines: resolvedLines,
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: _normalizeOptionalText(documentNumber),
        createdByUserId: userId,
        tx: activeTx,
      );

      await _commitDocumentDrafts(
        sourceId: transferId,
        drafts: documentDrafts,
        tx: activeTx,
      );

      return _loadMovementById(transferId, tx: activeTx);
    });
  }

  @override
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
    int warehouseId = DatabaseSchemaV2.defaultWarehouseId,
    String? description,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }
    if (lines.isEmpty) {
      throw const EmptyInvoiceFailure();
    }
    for (final line in lines) {
      if (!line.quantity.isPositive) {
        throw const InvalidQuantityFailure();
      }
    }

    await _requireWarehouse(warehouseId, tx: tx);
    final userId = await _resolveActingUserId(createdByUserId, tx: tx);

    lines = await _resolveSaleStockLines(lines, tx: tx);

    final totalsByProduct = <int, ScaledQuantity>{};
    for (final line in lines) {
      totalsByProduct[line.productId] =
          (totalsByProduct[line.productId] ?? ScaledQuantity.zero) +
          line.quantity;
    }

    for (final entry in totalsByProduct.entries) {
      final product = await _requireProduct(
        entry.key,
        tx: tx,
        requireActive: true,
      );
      if (product.type != ProductType.saleable) {
        throw ConsumableNotSaleableFailure(
          productId: product.id,
          productName: product.name,
        );
      }
      final available = ScaledQuantity(
        await _dao.queryProductBalance(
          product.id,
          warehouseId: warehouseId,
          tx: tx,
        ),
      );
      if (available < entry.value) {
        throw InsufficientStockFailure(
          productId: product.id,
          productName: product.name,
          availableQuantity: available,
          requestedQuantity: entry.value,
        );
      }
    }

    final createdAtIso = IsoDate.formatTimestamp(_clock.now());
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
    final int movementId;
    try {
      movementId = await _dao.insertMovement(
        movementTypeDbValue: StockMovementType.sale.dbValue,
        directionDbValue: MovementDirection.outDirection.dbValue,
        occurredAtIso: occurredAtIso,
        warehouseId: warehouseId,
        description: _normalizeOptionalText(description),
        saleId: saleId,
        createdByUserId: userId,
        statusDbValue: LedgerStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
      for (final line in lines) {
        await _dao.insertMovementLine(
          movementId: movementId,
          productId: line.productId,
          quantityScaled: line.quantity.scaledValue,
          lineDescription: _normalizeOptionalText(line.lineDescription),
          tx: tx,
        );
      }
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }

    return _loadMovementById(movementId, tx: tx);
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
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }
    if (lines.isEmpty) {
      throw const EmptyInvoiceFailure();
    }

    final header = await _dao.getMovementHeaderBySaleId(saleId, tx: tx);
    if (header == null) {
      throw const NotFoundFailure();
    }
    final movementId = header['id']! as int;
    final status = LedgerStatus.fromDbValue(header['status']! as String);
    if (status != LedgerStatus.posted) {
      throw const ValidationFailure(
        message: 'لا يمكن تعديل حركة مخزون غير معتمدة.',
        code: 'cannot_edit_non_posted_movement',
      );
    }

    final oldWarehouseId =
        header['warehouse_id'] as int? ?? DatabaseSchemaV2.defaultWarehouseId;
    final oldLineRows = await _dao.getMovementLinesByMovementIds(<int>[
      movementId,
    ], tx: tx);
    final oldLines = oldLineRows.map(_mapLineRow).toList(growable: false);

    await _requireWarehouse(warehouseId, tx: tx);

    lines = await _resolveSaleStockLines(lines, tx: tx);

    final productNames = <int, String>{};
    final newTotalsByProduct = <int, ScaledQuantity>{};
    for (final line in lines) {
      if (!line.quantity.isPositive) {
        throw const InvalidQuantityFailure();
      }
      final product = await _requireProduct(
        line.productId,
        tx: tx,
        requireActive: true,
      );
      if (product.type != ProductType.saleable) {
        throw ConsumableNotSaleableFailure(
          productId: product.id,
          productName: product.name,
        );
      }
      productNames[product.id] = product.name;
      newTotalsByProduct[product.id] =
          (newTotalsByProduct[product.id] ?? ScaledQuantity.zero) +
          line.quantity;
    }

    try {
      final updatedRows = await _dao.updateMovementHeader(
        movementId: movementId,
        warehouseId: warehouseId,
        targetWarehouseId: null,
        occurredAtIso: IsoDate.formatTimestamp(occurredAt),
        description: _normalizeOptionalText(description),
        documentNumber: null,
        tx: tx,
      );
      if (updatedRows == 0) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل حركة مخزون غير معتمدة.',
          code: 'cannot_edit_non_posted_movement',
        );
      }
      await _dao.deleteMovementLines(movementId, tx: tx);
      for (final line in lines) {
        await _dao.insertMovementLine(
          movementId: movementId,
          productId: line.productId,
          quantityScaled: line.quantity.scaledValue,
          lineDescription: _normalizeOptionalText(line.lineDescription),
          tx: tx,
        );
      }
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }

    final affectedWarehouses = <int>{oldWarehouseId, warehouseId};
    final affectedProducts = <int, String?>{
      for (final oldLine in oldLines) oldLine.productId: oldLine.productName,
      for (final entry in productNames.entries) entry.key: entry.value,
    };

    for (final pEntry in affectedProducts.entries) {
      for (final wId in affectedWarehouses) {
        final rawBalance = await _dao.queryProductBalance(
          pEntry.key,
          warehouseId: wId,
          tx: tx,
        );
        if (rawBalance < 0) {
          final requestedForProduct =
              (wId == warehouseId ? newTotalsByProduct[pEntry.key] : null) ??
              ScaledQuantity.zero;
          final availableBeforeNewLine =
              rawBalance + requestedForProduct.scaledValue;
          final availableQty = availableBeforeNewLine > 0 && wId == warehouseId
              ? ScaledQuantity(availableBeforeNewLine)
              : ScaledQuantity.zero;
          final requestedQty =
              wId == warehouseId && requestedForProduct.isPositive
              ? requestedForProduct
              : ScaledQuantity(-rawBalance);
          throw InsufficientStockFailure(
            productId: pEntry.key,
            productName: pEntry.value,
            availableQuantity: availableQty,
            requestedQuantity: requestedQty,
          );
        }
      }
    }

    return _loadMovementById(movementId, tx: tx);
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
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }

    final result = await _runInTx(tx, (activeTx) async {
      final header = await _dao.getMovementHeaderById(movementId, tx: activeTx);
      if (header == null) {
        throw const NotFoundFailure();
      }
      final status = LedgerStatus.fromDbValue(header['status']! as String);
      if (status != LedgerStatus.posted) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل حركة معكوسة أو غير معتمدة.',
          code: 'cannot_edit_non_posted_movement',
        );
      }
      final movementType = StockMovementType.fromDbValue(
        header['movement_type']! as String,
      );
      if (movementType == StockMovementType.correction ||
          movementType == StockMovementType.sale) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل حركات البيع أو التصحيح مباشرة.',
          code: 'cannot_edit_movement_type',
        );
      }

      final oldWarehouseId =
          header['warehouse_id'] as int? ?? DatabaseSchemaV2.defaultWarehouseId;
      final oldTargetWarehouseId = header['target_warehouse_id'] as int?;
      final userId = header['created_by']! as int;
      final oldLineRows = await _dao.getMovementLinesByMovementIds(<int>[
        movementId,
      ], tx: activeTx);
      final oldLines = oldLineRows.map(_mapLineRow).toList(growable: false);

      await _requireWarehouse(warehouseId, tx: activeTx);
      if (movementType == StockMovementType.transfer) {
        if (targetWarehouseId == null || targetWarehouseId == warehouseId) {
          throw const ValidationFailure(
            message: 'يجب اختيار مخزن مصدر ومخزن وجهة مختلفين.',
            code: 'same_warehouse_transfer',
          );
        }
        await _requireWarehouse(targetWarehouseId, tx: activeTx);
      } else if (targetWarehouseId != null) {
        throw const ValidationFailure(
          message: 'لا يدعم هذا النوع من الحركات مخزن وجهة.',
          code: 'unexpected_target_warehouse',
        );
      }

      if (lines.isEmpty) {
        throw const ValidationFailure(
          message: 'أضف منتجاً واحداً على الأقل.',
          code: 'empty_movement_lines',
        );
      }

      final effectiveLines = movementType == StockMovementType.issue
          ? await _resolveMovementVariantLines(lines, tx: activeTx)
          : lines;

      final productNames = <int, String>{};
      if (movementType == StockMovementType.opening) {
        if (effectiveLines.length != 1) {
          throw const ValidationFailure(
            message: 'الرصيد الافتتاحي يخص منتجاً واحداً فقط.',
            code: 'opening_single_line_only',
          );
        }
        if (effectiveLines.single.quantity.isNegative) {
          throw const InvalidQuantityFailure(
            message: AppErrorMessages.quantityMustBeNonNegative,
          );
        }
        await _requireNonVariantProduct(
          effectiveLines.single.productId,
          tx: activeTx,
        );
        final product = await _requireProduct(
          effectiveLines.single.productId,
          tx: activeTx,
          requireActive: true,
        );
        productNames[effectiveLines.single.productId] = product.name;

        final oldProductId = oldLines.isEmpty ? null : oldLines.first.productId;
        if (effectiveLines.single.productId != oldProductId ||
            warehouseId != oldWarehouseId) {
          final duplicateOpening = await _dao.hasOpeningMovement(
            effectiveLines.single.productId,
            warehouseId: warehouseId,
            tx: activeTx,
          );
          if (duplicateOpening) {
            throw DuplicateOpeningBalanceFailure(
              target: OpeningBalanceTarget.product,
              productId: effectiveLines.single.productId,
            );
          }
        }
      } else {
        for (final line in effectiveLines) {
          if (!line.quantity.isPositive) {
            throw const InvalidQuantityFailure();
          }
          if (movementType != StockMovementType.issue) {
            await _requireNonVariantProduct(line.productId, tx: activeTx);
          }
          final product = await _requireProduct(
            line.productId,
            tx: activeTx,
            requireActive: true,
          );
          productNames[line.productId] = product.name;
        }
      }

      if (movementType == StockMovementType.receipt) {
        final isDocRequired = await isReceiptDocumentRequired(tx: activeTx);
        if (isDocRequired) {
          final existingDocs = await _documentsRepository.listBySource(
            sourceType: DocumentSourceType.stockMovement,
            sourceId: movementId,
            tx: activeTx,
          );
          final removedSet = removedDocumentIds.toSet();
          final remainingCount =
              existingDocs.where((d) => !removedSet.contains(d.id)).length +
              addedDocuments.length;
          if (remainingCount <= 0) {
            throw const ValidationFailure(
              message: 'إرفاق صورة مستند التوريد مطلوب حسب إعدادات التطبيق.',
              code: 'receipt_document_required',
            );
          }
        }
        await _ensureOpeningBalancesForWarehouse(
          warehouseId: warehouseId,
          productNamesById: productNames,
          occurredAt: occurredAt,
          createdByUserId: userId,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
          tx: activeTx,
        );
      } else if (movementType == StockMovementType.transfer &&
          targetWarehouseId != null) {
        await _ensureOpeningBalancesForWarehouse(
          warehouseId: targetWarehouseId,
          productNamesById: productNames,
          occurredAt: occurredAt,
          createdByUserId: userId,
          adoptZeroOpeningIfMissing: true,
          tx: activeTx,
        );
      }

      try {
        final updatedRows = await _dao.updateMovementHeader(
          movementId: movementId,
          warehouseId: warehouseId,
          targetWarehouseId: movementType == StockMovementType.transfer
              ? targetWarehouseId
              : null,
          occurredAtIso: IsoDate.formatTimestamp(occurredAt),
          description: _normalizeOptionalText(description),
          documentNumber: _normalizeOptionalText(documentNumber),
          tx: activeTx,
        );
        if (updatedRows == 0) {
          throw const ValidationFailure(
            message: 'لا يمكن تعديل حركة معكوسة أو غير معتمدة.',
            code: 'cannot_edit_non_posted_movement',
          );
        }

        await _dao.deleteMovementLines(movementId, tx: activeTx);
        for (final line in effectiveLines) {
          await _dao.insertMovementLine(
            movementId: movementId,
            productId: line.productId,
            quantityScaled: line.quantity.scaledValue,
            lineDescription: _normalizeOptionalText(line.lineDescription),
            tx: activeTx,
          );
        }
      } on DatabaseException catch (error) {
        throw _translateDbException(
          error,
          productId: effectiveLines.first.productId,
        );
      }

      // Enforce non-negative stock across EVERY affected (product, warehouse).
      final affectedWarehouses = <int>{
        oldWarehouseId,
        warehouseId,
        ?oldTargetWarehouseId,
        ?targetWarehouseId,
      };
      final affectedProducts = <int, String?>{
        for (final oldLine in oldLines) oldLine.productId: oldLine.productName,
        for (final newLine in effectiveLines)
          newLine.productId: productNames[newLine.productId],
      };

      for (final pEntry in affectedProducts.entries) {
        for (final wId in affectedWarehouses) {
          final rawBalance = await _dao.queryProductBalance(
            pEntry.key,
            warehouseId: wId,
            tx: activeTx,
          );
          if (rawBalance < 0) {
            throw InsufficientStockFailure(
              productId: pEntry.key,
              productName: pEntry.value,
              availableQuantity: ScaledQuantity.zero,
              requestedQuantity: ScaledQuantity(-rawBalance),
            );
          }
        }
      }

      List<String> deletedPaths = const <String>[];
      if (removedDocumentIds.isNotEmpty) {
        deletedPaths = await _documentsRepository.deleteByIdsForSource(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: movementId,
          documentIds: removedDocumentIds,
          tx: activeTx,
        );
      }

      await _commitDocumentDrafts(
        sourceId: movementId,
        drafts: addedDocuments,
        tx: activeTx,
      );

      final updatedMovement = await _loadMovementById(movementId, tx: activeTx);
      return (movement: updatedMovement, deletedPaths: deletedPaths);
    });

    if (tx == null && result.deletedPaths.isNotEmpty) {
      await _documentsRepository.cleanupCommittedFiles(result.deletedPaths);
    }

    return result.movement;
  }

  @override
  Future<StockLedgerEntry?> getMovementDetails(
    int movementId, {
    TransactionContext? tx,
  }) async {
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }
    final header = await _dao.getStockLedgerHeaderById(movementId, tx: tx);
    if (header == null) {
      return null;
    }
    final lineRows = await _dao.getMovementLinesByMovementIds(<int>[
      movementId,
    ], tx: tx);
    final lines = lineRows.map(_mapLineRow).toList(growable: false);
    final attachments = await _documentsRepository.listBySource(
      sourceType: DocumentSourceType.stockMovement,
      sourceId: movementId,
      tx: tx,
    );
    return _mapLedgerEntry(
      header: header,
      lines: lines,
      attachments: attachments,
    );
  }

  @override
  Future<StockMovement> reverseMovement({
    required int movementId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (movementId <= 0) {
      throw const NotFoundFailure();
    }

    return _runInTx(tx, (activeTx) async {
      final header = await _dao.getMovementHeaderById(movementId, tx: activeTx);
      if (header == null) {
        throw const NotFoundFailure();
      }
      return _reverseHeaderInTx(
        header: header,
        occurredAt: occurredAt,
        reason: reason,
        createdByUserId: createdByUserId,
        tx: activeTx,
      );
    });
  }

  @override
  Future<StockMovement> reverseSaleStockMovement({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }

    final header = await _dao.getMovementHeaderBySaleId(saleId, tx: tx);
    if (header == null) {
      throw const NotFoundFailure();
    }
    return _reverseHeaderInTx(
      header: header,
      occurredAt: occurredAt,
      reason: reason,
      createdByUserId: createdByUserId,
      tx: tx,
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
    final dayBounds = day == null ? null : IsoDate.localDayBounds(day);
    final headers = await _dao.queryStockLedgerHeaders(
      productId: productId,
      warehouseId: warehouseId,
      movementTypeDbValue: type?.dbValue,
      startOccurredAtIso: dayBounds?.startInclusive,
      endOccurredAtIso: dayBounds?.endInclusive,
      limit: limit,
      offset: offset,
      tx: tx,
    );
    if (headers.isEmpty) {
      return const <StockLedgerEntry>[];
    }

    final movementIds = headers
        .map((row) => row['id']! as int)
        .toList(growable: false);
    final lineRows = await _dao.getMovementLinesByMovementIds(
      movementIds,
      tx: tx,
    );

    final linesByMovement = <int, List<StockMovementLine>>{};
    for (final row in lineRows) {
      final line = _mapLineRow(row);
      linesByMovement
          .putIfAbsent(line.movementId, () => <StockMovementLine>[])
          .add(line);
    }

    final docsBySource = await _documentsRepository.listBySourceIds(
      sourceType: DocumentSourceType.stockMovement,
      sourceIds: movementIds,
      tx: tx,
    );

    return headers
        .map((row) {
          final id = row['id']! as int;
          return _mapLedgerEntry(
            header: row,
            lines: List<StockMovementLine>.unmodifiable(
              linesByMovement[id] ?? const <StockMovementLine>[],
            ),
            attachments: List<DocumentAttachment>.unmodifiable(
              docsBySource[id] ?? const <DocumentAttachment>[],
            ),
          );
        })
        .toList(growable: false);
  }

  @override
  Future<bool> isReceiptDocumentRequired({TransactionContext? tx}) async {
    final raw = await _dao.readAppSetting(
      AppSettingKeys.requireReceiptDocument,
      tx: tx,
    );
    return raw?.trim().toLowerCase() == 'true';
  }

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) async {
    final raw = await _dao.readAppSetting(AppSettingKeys.activeUserId, tx: tx);
    final parsed = int.tryParse(raw?.trim() ?? '');
    if (parsed != null && parsed > 0) {
      final user = await _dao.getUserById(parsed, tx: tx);
      if (user != null && (user['is_active']! as int) == 1) {
        return parsed;
      }
    }
    return LocalUser.defaultPrimaryUserId;
  }

  Future<StockMovement> _reverseHeaderInTx({
    required Map<String, Object?> header,
    required DateTime occurredAt,
    required String? reason,
    required int? createdByUserId,
    required TransactionContext tx,
  }) async {
    final movementId = header['id']! as int;
    final status = LedgerStatus.fromDbValue(header['status']! as String);
    if (status == LedgerStatus.reversed) {
      throw const AlreadyReversedFailure();
    }
    if (status != LedgerStatus.posted) {
      throw const ValidationFailure(
        message: 'لا يمكن عكس حركة غير معتمدة.',
        code: 'cannot_reverse_unposted',
      );
    }

    final movementType = StockMovementType.fromDbValue(
      header['movement_type']! as String,
    );
    if (movementType == StockMovementType.correction) {
      throw const ValidationFailure(
        message: 'لا يمكن عكس حركة تصحيح.',
        code: 'cannot_reverse_correction',
      );
    }

    final warehouseId =
        header['warehouse_id'] as int? ?? DatabaseSchemaV2.defaultWarehouseId;
    final targetWarehouseId = header['target_warehouse_id'] as int?;
    final direction = MovementDirection.fromDbValue(
      header['direction']! as String,
    );
    final lineRows = await _dao.getMovementLinesByMovementIds(<int>[
      movementId,
    ], tx: tx);
    final lines = lineRows.map(_mapLineRow).toList(growable: false);
    if (lines.isEmpty || lines.any((line) => !line.quantity.isPositive)) {
      throw const ValidationFailure(
        message: 'لا يمكن عكس حركة بكمية صفر.',
        code: 'cannot_reverse_zero_quantity',
      );
    }

    final int? warehouseToCheck;
    if (movementType == StockMovementType.transfer) {
      warehouseToCheck = targetWarehouseId;
    } else if (direction == MovementDirection.inDirection) {
      warehouseToCheck = warehouseId;
    } else {
      warehouseToCheck = null;
    }

    if (warehouseToCheck != null) {
      final reductionsByProduct = <int, ScaledQuantity>{};
      final namesByProduct = <int, String?>{};
      for (final line in lines) {
        reductionsByProduct[line.productId] =
            (reductionsByProduct[line.productId] ?? ScaledQuantity.zero) +
            line.quantity;
        namesByProduct[line.productId] = line.productName;
      }

      for (final entry in reductionsByProduct.entries) {
        final available = ScaledQuantity(
          await _dao.queryProductBalance(
            entry.key,
            warehouseId: warehouseToCheck,
            tx: tx,
          ),
        );
        if (available < entry.value) {
          throw InsufficientStockFailure(
            productId: entry.key,
            productName: namesByProduct[entry.key],
            availableQuantity: available,
            requestedQuantity: entry.value,
          );
        }
      }
    }

    final userId = await _resolveActingUserId(createdByUserId, tx: tx);
    final updatedCount = await _dao.markMovementReversed(movementId, tx: tx);
    if (updatedCount == 0) {
      throw const AlreadyReversedFailure();
    }

    final normalizedReason = _normalizeOptionalText(reason);
    final createdAtIso = IsoDate.formatTimestamp(_clock.now());
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
    final int correctionId;
    try {
      // `sale_id` must stay NULL on correction rows because
      // `idx_stock_movements_sale_id` is unique; reversal linkage is stored in
      // `reversed_id`.
      correctionId = await _dao.insertMovement(
        movementTypeDbValue: StockMovementType.correction.dbValue,
        directionDbValue: direction.opposite.dbValue,
        occurredAtIso: occurredAtIso,
        warehouseId: warehouseId,
        targetWarehouseId: targetWarehouseId,
        description: normalizedReason ?? 'عكس حركة #$movementId',
        reversedId: movementId,
        createdByUserId: userId,
        statusDbValue: LedgerStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
      for (final line in lines) {
        await _dao.insertMovementLine(
          movementId: correctionId,
          productId: line.productId,
          quantityScaled: line.quantity.scaledValue,
          lineDescription: line.lineDescription,
          tx: tx,
        );
      }
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }

    return _loadMovementById(correctionId, tx: tx);
  }

  List<StockMovementLineInput> _resolvePositiveLines({
    int? productId,
    ScaledQuantity? quantity,
    List<StockMovementLineInput>? lines,
  }) {
    final resolved =
        lines ??
        (productId != null && quantity != null
            ? <StockMovementLineInput>[
                StockMovementLineInput(
                  productId: productId,
                  quantity: quantity,
                ),
              ]
            : const <StockMovementLineInput>[]);
    if (resolved.isEmpty) {
      throw const ValidationFailure(
        message: 'أضف منتجاً واحداً على الأقل.',
        code: 'empty_movement_lines',
      );
    }
    final seen = <int>{};
    for (final line in resolved) {
      if (!line.quantity.isPositive) {
        throw const InvalidQuantityFailure();
      }
      if (!seen.add(line.productId)) {
        throw const ValidationFailure(
          message: 'لا يمكن تكرار نفس المنتج في أكثر من سطر.',
          code: 'duplicate_product_line',
        );
      }
    }
    return resolved;
  }

  List<PendingDocumentDraft> _mergeDrafts({
    PendingDocumentDraft? single,
    List<PendingDocumentDraft> multiple = const <PendingDocumentDraft>[],
  }) {
    if (single == null) {
      return multiple;
    }
    if (multiple.isEmpty) {
      return <PendingDocumentDraft>[single];
    }
    if (multiple.contains(single)) {
      return multiple;
    }
    return <PendingDocumentDraft>[single, ...multiple];
  }

  /// Maps sale lines of product variants onto their parent product so stock
  /// is always deducted from the general product (one level only). The variant
  /// name is kept as the movement line description for traceability.
  Future<List<SaleStockDeductionLine>> _resolveSaleStockLines(
    List<SaleStockDeductionLine> lines, {
    required TransactionContext tx,
  }) async {
    final resolved = <SaleStockDeductionLine>[];
    for (final line in lines) {
      final product = await _requireProduct(
        line.productId,
        tx: tx,
        requireActive: true,
      );
      final parentId = await _dao.queryParentProductId(line.productId, tx: tx);
      if (parentId == null) {
        resolved.add(line);
        continue;
      }
      resolved.add(
        SaleStockDeductionLine(
          productId: parentId,
          quantity: line.quantity,
          lineDescription: line.lineDescription ?? product.name,
        ),
      );
    }
    return resolved;
  }

  /// Maps issue lines of product variants onto their parent product so stock
  /// is always deducted from the general product, preserving the variant name
  /// as the line description.
  Future<List<StockMovementLineInput>> _resolveMovementVariantLines(
    List<StockMovementLineInput> lines, {
    required TransactionContext tx,
  }) async {
    final resolved = <StockMovementLineInput>[];
    for (final line in lines) {
      final product = await _requireProduct(
        line.productId,
        tx: tx,
        requireActive: true,
      );
      final parentId = await _dao.queryParentProductId(line.productId, tx: tx);
      if (parentId == null) {
        resolved.add(line);
        continue;
      }
      resolved.add(
        StockMovementLineInput(
          productId: parentId,
          quantity: line.quantity,
          lineDescription:
              _normalizeOptionalText(line.lineDescription) ?? product.name,
        ),
      );
    }
    return resolved;
  }

  /// Rejects operations that create/own stock directly on a variant product
  /// (opening balances, receipts, and transfers).
  Future<void> _requireNonVariantProduct(
    int productId, {
    required TransactionContext tx,
  }) async {
    final parentId = await _dao.queryParentProductId(productId, tx: tx);
    if (parentId != null) {
      throw const ValidationFailure(
        message: 'هذا المنتج صنف فرعي؛ تُسجّل حركات المخزون على المنتج الأب.',
        code: 'variant_stock_not_allowed',
      );
    }
  }

  Future<Map<int, String>> _verifyOutboundLinesAvailability({
    required int warehouseId,
    required List<StockMovementLineInput> lines,
    required TransactionContext tx,
  }) async {
    final productNames = <int, String>{};
    for (final line in lines) {
      final product = await _requireProduct(
        line.productId,
        tx: tx,
        requireActive: true,
      );
      productNames[line.productId] = product.name;
      final available = ScaledQuantity(
        await _dao.queryProductBalance(
          line.productId,
          warehouseId: warehouseId,
          tx: tx,
        ),
      );
      if (available < line.quantity) {
        throw InsufficientStockFailure(
          productId: line.productId,
          productName: product.name,
          availableQuantity: available,
          requestedQuantity: line.quantity,
        );
      }
    }
    return productNames;
  }

  Future<void> _ensureOpeningBalancesForWarehouse({
    required int warehouseId,
    required Map<int, String> productNamesById,
    required DateTime occurredAt,
    required int createdByUserId,
    required bool adoptZeroOpeningIfMissing,
    required TransactionContext tx,
  }) async {
    for (final entry in productNamesById.entries) {
      final hasOpening = await _dao.hasOpeningMovement(
        entry.key,
        warehouseId: warehouseId,
        tx: tx,
      );
      if (hasOpening) {
        continue;
      }
      if (!adoptZeroOpeningIfMissing) {
        throw ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.product,
          productId: entry.key,
          productName: entry.value,
        );
      }
      await _insertMultiLineMovement(
        movementType: StockMovementType.opening,
        direction: MovementDirection.inDirection,
        warehouseId: warehouseId,
        lines: <StockMovementLineInput>[
          StockMovementLineInput(
            productId: entry.key,
            quantity: ScaledQuantity.zero,
          ),
        ],
        occurredAt: occurredAt,
        description: 'رصيد افتتاحي تلقائي (صفر)',
        documentNumber: null,
        createdByUserId: createdByUserId,
        tx: tx,
      );
    }
  }

  Future<void> _commitDocumentDrafts({
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    required TransactionContext tx,
  }) async {
    if (drafts.isEmpty) {
      return;
    }
    if (drafts.length == 1) {
      await _commitPendingDocumentUseCase(
        sourceType: DocumentSourceType.stockMovement,
        sourceId: sourceId,
        draft: drafts.single,
        tx: tx,
      );
      return;
    }
    await _documentsRepository.saveAllForSource(
      sourceType: DocumentSourceType.stockMovement,
      sourceId: sourceId,
      drafts: drafts,
      tx: tx,
    );
  }

  Future<int> _insertMultiLineMovement({
    required StockMovementType movementType,
    required MovementDirection direction,
    required int warehouseId,
    int? targetWarehouseId,
    required List<StockMovementLineInput> lines,
    required DateTime occurredAt,
    required String? description,
    required String? documentNumber,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    final createdAtIso = IsoDate.formatTimestamp(_clock.now());
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
    try {
      final movementId = await _dao.insertMovement(
        movementTypeDbValue: movementType.dbValue,
        directionDbValue: direction.dbValue,
        occurredAtIso: occurredAtIso,
        warehouseId: warehouseId,
        targetWarehouseId: targetWarehouseId,
        description: description,
        documentNumber: documentNumber,
        createdByUserId: createdByUserId,
        statusDbValue: LedgerStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
      for (final line in lines) {
        await _dao.insertMovementLine(
          movementId: movementId,
          productId: line.productId,
          quantityScaled: line.quantity.scaledValue,
          lineDescription: _normalizeOptionalText(line.lineDescription),
          tx: tx,
        );
      }
      return movementId;
    } on DatabaseException catch (error) {
      throw _translateDbException(error, productId: lines.first.productId);
    }
  }

  Future<StockMovement> _loadMovementById(
    int movementId, {
    required TransactionContext tx,
  }) async {
    final header = await _dao.getMovementHeaderById(movementId, tx: tx);
    if (header == null) {
      throw const NotFoundFailure();
    }
    final lineRows = await _dao.getMovementLinesByMovementIds(<int>[
      movementId,
    ], tx: tx);
    return StockMovement(
      id: header['id']! as int,
      movementType: StockMovementType.fromDbValue(
        header['movement_type']! as String,
      ),
      direction: MovementDirection.fromDbValue(header['direction']! as String),
      occurredAt: IsoDate.parseTimestamp(header['occurred_at']! as String),
      warehouseId:
          header['warehouse_id'] as int? ?? DatabaseSchemaV2.defaultWarehouseId,
      targetWarehouseId: header['target_warehouse_id'] as int?,
      description: header['description'] as String?,
      documentNumber: header['document_number'] as String?,
      saleId: header['sale_id'] as int?,
      reversedId: header['reversed_id'] as int?,
      createdByUserId: header['created_by']! as int,
      status: LedgerStatus.fromDbValue(header['status']! as String),
      createdAt: IsoDate.parseTimestamp(header['created_at']! as String),
      lines: List<StockMovementLine>.unmodifiable(
        lineRows.map(_mapLineRow).toList(growable: false),
      ),
    );
  }

  Future<void> _requireWarehouse(
    int warehouseId, {
    required TransactionContext? tx,
  }) async {
    final row = await _dao.queryWarehouseById(warehouseId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }
    if ((row['is_active']! as int) != 1) {
      throw const InactiveEntityFailure();
    }
  }

  Future<({int id, String name, ProductType type})> _requireProduct(
    int productId, {
    required TransactionContext? tx,
    required bool requireActive,
  }) async {
    final row = await _dao.queryProductInfo(productId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }
    final isActive = (row['is_active']! as int) == 1;
    if (requireActive && !isActive) {
      throw const InactiveEntityFailure();
    }
    return (
      id: row['id']! as int,
      name: row['name']! as String,
      type: ProductType.fromDbValue(row['product_type']! as String),
    );
  }

  Future<int> _resolveActingUserId(
    int? createdByUserId, {
    required TransactionContext tx,
  }) async {
    if (createdByUserId == null) {
      return resolveActiveUserId(tx: tx);
    }
    final user = await _dao.getUserById(createdByUserId, tx: tx);
    if (user == null) {
      throw const NotFoundFailure();
    }
    if ((user['is_active']! as int) != 1) {
      throw const InactiveEntityFailure();
    }
    return createdByUserId;
  }

  static StockLedgerEntry _mapLedgerEntry({
    required Map<String, Object?> header,
    required List<StockMovementLine> lines,
    required List<DocumentAttachment> attachments,
  }) {
    return StockLedgerEntry(
      id: header['id']! as int,
      movementType: StockMovementType.fromDbValue(
        header['movement_type']! as String,
      ),
      direction: MovementDirection.fromDbValue(header['direction']! as String),
      occurredAt: IsoDate.parseTimestamp(header['occurred_at']! as String),
      warehouseId:
          header['warehouse_id'] as int? ?? DatabaseSchemaV2.defaultWarehouseId,
      warehouseName:
          header['warehouse_name'] as String? ??
          DatabaseSchemaV2.defaultWarehouseName,
      targetWarehouseId: header['target_warehouse_id'] as int?,
      targetWarehouseName: header['target_warehouse_name'] as String?,
      description: header['description'] as String?,
      documentNumber: header['document_number'] as String?,
      saleId: header['sale_id'] as int?,
      reversedId: header['reversed_id'] as int?,
      reversedByMovementId: header['reversed_by_movement_id'] as int?,
      createdByUserId: header['created_by']! as int,
      createdByDisplayName: header['created_by_display_name']! as String,
      status: LedgerStatus.fromDbValue(header['status']! as String),
      createdAt: IsoDate.parseTimestamp(header['created_at']! as String),
      lines: lines,
      attachment: attachments.isEmpty ? null : attachments.first,
      attachments: attachments,
    );
  }

  static ProductStockSummary _mapSummaryRow(Map<String, Object?> row) {
    final balance = ScaledQuantity((row['current_balance']! as num).toInt());
    final thresholdScaled = row['low_stock_threshold'] as int?;
    final threshold = thresholdScaled == null
        ? null
        : ScaledQuantity(thresholdScaled);
    final isLowStock = threshold != null && balance <= threshold;
    return ProductStockSummary(
      productId: row['product_id']! as int,
      productName: row['product_name']! as String,
      productType: ProductType.fromDbValue(row['product_type']! as String),
      unitId: row['unit_id'] as int?,
      unitName: row['unit_name']! as String,
      currentBalance: balance,
      lowStockThreshold: threshold,
      hasOpeningBalance:
          ((row['has_opening_balance'] as num?)?.toInt() ?? 0) == 1,
      isLowStock: isLowStock,
      isActive: (row['is_active']! as int) == 1,
    );
  }

  static StockMovementLine _mapLineRow(Map<String, Object?> row) {
    return StockMovementLine(
      id: row['id']! as int,
      movementId: row['movement_id']! as int,
      productId: row['product_id']! as int,
      quantity: ScaledQuantity((row['quantity']! as num).toInt()),
      lineDescription: row['line_description'] as String?,
      productName: row['product_name'] as String?,
      unitName: row['unit_name'] as String?,
    );
  }

  static AppFailure _translateDbException(
    DatabaseException error, {
    int? productId,
  }) {
    final msg = error.toString();
    if (msg.contains('Product already has an opening stock balance')) {
      return DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.product,
        productId: productId,
        cause: error,
      );
    }
    if (msg.contains('Only opening stock movements may have zero quantity')) {
      return InvalidQuantityFailure(cause: error);
    }
    if (msg.contains('idx_stock_movements_sale_id')) {
      return ValidationFailure(
        message: 'تم خصم مخزون هذه الفاتورة مسبقاً.',
        code: 'duplicate_sale_stock_deduction',
        cause: error,
      );
    }
    if (msg.contains('idx_stock_movements_reversed_id')) {
      return AlreadyReversedFailure(cause: error);
    }
    if (msg.contains('FOREIGN KEY constraint failed')) {
      return NotFoundFailure(cause: error);
    }
    return TransactionAbortedFailure(cause: error);
  }

  static String? _normalizeOptionalText(String? input) {
    final trimmed = input?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}
