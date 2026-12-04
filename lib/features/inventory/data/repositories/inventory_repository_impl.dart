import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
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
    TransactionContext? tx,
  }) async {
    final rows = await _dao.queryStockSummaries(
      searchQuery: searchQuery,
      activeOnly: activeOnly,
      tx: tx,
    );
    return rows.map(_mapSummaryRow).toList(growable: false);
  }

  @override
  Future<ScaledQuantity> getProductBalance(
    int productId, {
    TransactionContext? tx,
  }) async {
    await _requireProduct(productId, tx: tx, requireActive: false);
    final rawBalance = await _dao.queryProductBalance(productId, tx: tx);
    return ScaledQuantity(rawBalance);
  }

  @override
  Future<bool> hasOpeningBalance(
    int productId, {
    TransactionContext? tx,
  }) async {
    await _requireProduct(productId, tx: tx, requireActive: false);
    return _dao.hasOpeningMovement(productId, tx: tx);
  }

  @override
  Future<StockMovement> postOpeningBalance({
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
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
      await _requireProduct(productId, tx: activeTx, requireActive: true);
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);

      final alreadyOpened = await _dao.hasOpeningMovement(
        productId,
        tx: activeTx,
      );
      if (alreadyOpened) {
        throw DuplicateOpeningBalanceFailure(
          target: OpeningBalanceTarget.product,
          productId: productId,
        );
      }

      final movementId = await _insertSingleLineMovement(
        movementType: StockMovementType.opening,
        direction: MovementDirection.inDirection,
        productId: productId,
        quantity: quantity,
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
    required int productId,
    required ScaledQuantity quantity,
    required DateTime occurredAt,
    String? description,
    String? documentNumber,
    PendingDocumentDraft? documentDraft,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (!quantity.isPositive) {
      throw const InvalidQuantityFailure();
    }

    return _runInTx(tx, (activeTx) async {
      final product = await _requireProduct(
        productId,
        tx: activeTx,
        requireActive: true,
      );
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);

      final isDocRequired = await isReceiptDocumentRequired(tx: activeTx);
      if (isDocRequired && documentDraft == null) {
        throw const ValidationFailure(
          message: 'إرفاق صورة مستند التوريد مطلوب حسب إعدادات التطبيق.',
          code: 'receipt_document_required',
        );
      }

      final hasOpening = await _dao.hasOpeningMovement(productId, tx: activeTx);
      if (!hasOpening) {
        if (!adoptZeroOpeningIfMissing) {
          throw ZeroOpeningConfirmationRequiredFailure(
            target: OpeningBalanceTarget.product,
            productId: productId,
            productName: product.name,
          );
        }

        await _insertSingleLineMovement(
          movementType: StockMovementType.opening,
          direction: MovementDirection.inDirection,
          productId: productId,
          quantity: ScaledQuantity.zero,
          occurredAt: occurredAt,
          description: 'رصيد افتتاحي تلقائي (صفر)',
          documentNumber: null,
          createdByUserId: userId,
          tx: activeTx,
        );
      }

      final receiptId = await _insertSingleLineMovement(
        movementType: StockMovementType.receipt,
        direction: MovementDirection.inDirection,
        productId: productId,
        quantity: quantity,
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: _normalizeOptionalText(documentNumber),
        createdByUserId: userId,
        tx: activeTx,
      );

      if (documentDraft != null) {
        await _commitPendingDocumentUseCase(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: receiptId,
          draft: documentDraft,
          tx: activeTx,
        );
      }

      return _loadMovementById(receiptId, tx: activeTx);
    });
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
  }) {
    if (!quantity.isPositive) {
      throw const InvalidQuantityFailure();
    }

    return _runInTx(tx, (activeTx) async {
      final product = await _requireProduct(
        productId,
        tx: activeTx,
        requireActive: true,
      );
      final userId = await _resolveActingUserId(createdByUserId, tx: activeTx);

      final available = ScaledQuantity(
        await _dao.queryProductBalance(productId, tx: activeTx),
      );
      if (available < quantity) {
        throw InsufficientStockFailure(
          productId: productId,
          productName: product.name,
          availableQuantity: available,
          requestedQuantity: quantity,
        );
      }

      final issueId = await _insertSingleLineMovement(
        movementType: StockMovementType.issue,
        direction: MovementDirection.outDirection,
        productId: productId,
        quantity: quantity,
        occurredAt: occurredAt,
        description: _normalizeOptionalText(description),
        documentNumber: _normalizeOptionalText(documentNumber),
        createdByUserId: userId,
        tx: activeTx,
      );

      if (documentDraft != null) {
        await _commitPendingDocumentUseCase(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: issueId,
          draft: documentDraft,
          tx: activeTx,
        );
      }

      return _loadMovementById(issueId, tx: activeTx);
    });
  }

  @override
  Future<StockMovement> recordSaleDeduction({
    required int saleId,
    required List<SaleStockDeductionLine> lines,
    required DateTime occurredAt,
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

    final userId = await _resolveActingUserId(createdByUserId, tx: tx);

    // Aggregate requested quantities per product so duplicate lines for the
    // same product cannot collectively exceed available stock.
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
        await _dao.queryProductBalance(product.id, tx: tx),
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
    StockMovementType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    final dayBounds = day == null ? null : IsoDate.localDayBounds(day);
    final headers = await _dao.queryStockLedgerHeaders(
      productId: productId,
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

    final attachments = await Future.wait<DocumentAttachment?>(
      movementIds.map(
        (id) => _documentsRepository.getBySource(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: id,
          tx: tx,
        ),
      ),
    );

    final entries = <StockLedgerEntry>[];
    for (var i = 0; i < headers.length; i++) {
      final row = headers[i];
      final id = row['id']! as int;
      entries.add(
        StockLedgerEntry(
          id: id,
          movementType: StockMovementType.fromDbValue(
            row['movement_type']! as String,
          ),
          direction: MovementDirection.fromDbValue(row['direction']! as String),
          occurredAt: IsoDate.parseTimestamp(row['occurred_at']! as String),
          description: row['description'] as String?,
          documentNumber: row['document_number'] as String?,
          saleId: row['sale_id'] as int?,
          reversedId: row['reversed_id'] as int?,
          reversedByMovementId: row['reversed_by_movement_id'] as int?,
          createdByUserId: row['created_by']! as int,
          createdByDisplayName: row['created_by_display_name']! as String,
          status: LedgerStatus.fromDbValue(row['status']! as String),
          createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
          lines: List<StockMovementLine>.unmodifiable(
            linesByMovement[id] ?? const <StockMovementLine>[],
          ),
          attachment: attachments[i],
        ),
      );
    }

    return entries;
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

    if (direction == MovementDirection.inDirection) {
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
          await _dao.queryProductBalance(entry.key, tx: tx),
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

  Future<int> _insertSingleLineMovement({
    required StockMovementType movementType,
    required MovementDirection direction,
    required int productId,
    required ScaledQuantity quantity,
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
        description: description,
        documentNumber: documentNumber,
        createdByUserId: createdByUserId,
        statusDbValue: LedgerStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
      await _dao.insertMovementLine(
        movementId: movementId,
        productId: productId,
        quantityScaled: quantity.scaledValue,
        tx: tx,
      );
      return movementId;
    } on DatabaseException catch (error) {
      throw _translateDbException(error, productId: productId);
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
