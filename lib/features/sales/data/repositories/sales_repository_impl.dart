import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';

import '../../domain/entities/sale.dart';
import '../../domain/entities/sale_details.dart';
import '../../domain/entities/sale_filter.dart';
import '../../domain/entities/sale_line.dart';
import '../../domain/entities/sale_line_input.dart';
import '../../domain/entities/sale_status.dart';
import '../../domain/repositories/sales_repository.dart';
import '../datasources/sales_dao.dart';

typedef _ComputedLine = ({
  SaleLineInput input,
  Money lineTotal,
  String productName,
  String unitName,
});

/// SQLite-backed implementation of [SalesRepository].
class SalesRepositoryImpl implements SalesRepository {
  const SalesRepositoryImpl({
    required this.dao,
    required this.documentsRepository,
    this.clock = const SystemClock(),
  });

  final SalesDao dao;
  final DocumentsRepository documentsRepository;
  final Clock clock;

  @override
  Future<int> resolveActiveUserId({TransactionContext? tx}) {
    return dao.getActiveUserId(tx: tx);
  }

  @override
  Future<int> resolveSalesWarehouseId({TransactionContext? tx}) {
    return dao.getSalesWarehouseId(tx: tx);
  }

  Future<String> _requireActiveWarehouse(
    int warehouseId, {
    required TransactionContext tx,
  }) async {
    final row = await dao.getWarehouseById(warehouseId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure(message: 'المخزن المحدد غير موجود.');
    }
    if ((row['is_active'] as int) != 1) {
      throw const InactiveEntityFailure();
    }
    return row['name']! as String;
  }

  Future<({Money total, List<_ComputedLine> computedLines})>
  _validateAndComputeLines(
    List<SaleLineInput> lines, {
    required TransactionContext tx,
  }) async {
    final productIds = lines.map((l) => l.productId).toList(growable: false);
    final productsById = await dao.getProductsByIds(productIds, tx: tx);

    var total = Money.zero;
    final computedLines = <_ComputedLine>[];

    for (final line in lines) {
      final productRow = productsById[line.productId];
      if (productRow == null) {
        throw const NotFoundFailure();
      }

      final productName = productRow['name'] as String;
      final unitName = productRow['unit_name'] as String;
      final isActive = (productRow['is_active'] as int) == 1;
      final productType = ProductType.fromDbValue(
        productRow['product_type'] as String,
      );

      if (productType != ProductType.saleable) {
        throw ConsumableNotSaleableFailure(
          productId: line.productId,
          productName: productName,
        );
      }
      if (!isActive) {
        throw const InactiveEntityFailure();
      }

      final lineTotal = line.unitPrice.multiplyByScaledQuantity(line.quantity);
      total = total + lineTotal;
      computedLines.add((
        input: line,
        lineTotal: lineTotal,
        productName: productName,
        unitName: unitName,
      ));
    }

    return (total: total, computedLines: computedLines);
  }

  @override
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
    int warehouseId = 1,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  }) async {
    final userRow = await dao.getUserById(createdByUserId, tx: tx);
    if (userRow == null) {
      throw const NotFoundFailure();
    }
    if ((userRow['is_active'] as int) != 1) {
      throw const InactiveEntityFailure();
    }

    final warehouseName = await _requireActiveWarehouse(warehouseId, tx: tx);
    final computed = await _validateAndComputeLines(lines, tx: tx);

    final compactDate = IsoDate.formatCompactDate(occurredAt);
    final invoiceNumber = await dao.allocateNextInvoiceNumber(
      compactDate: compactDate,
      tx: tx,
    );
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
    final createdAt = clock.now();
    final createdAtIso = IsoDate.formatTimestamp(createdAt);

    final saleId = await dao.insertSale(
      invoiceNumber: invoiceNumber,
      warehouseId: warehouseId,
      occurredAtIso: occurredAtIso,
      createdByUserId: createdByUserId,
      statusDbValue: SaleStatus.posted.dbValue,
      totalMinor: computed.total.minorAmount,
      createdAtIso: createdAtIso,
      tx: tx,
    );

    final insertedLines = <SaleLine>[];
    for (final item in computed.computedLines) {
      final lineId = await dao.insertSaleLine(
        saleId: saleId,
        productId: item.input.productId,
        quantityScaled: item.input.quantity.scaledValue,
        unitPriceMinor: item.input.unitPrice.minorAmount,
        lineTotalMinor: item.lineTotal.minorAmount,
        tx: tx,
      );
      insertedLines.add(
        SaleLine(
          id: lineId,
          saleId: saleId,
          productId: item.input.productId,
          quantity: item.input.quantity,
          unitPrice: item.input.unitPrice,
          lineTotal: item.lineTotal,
          productName: item.productName,
          unitName: item.unitName,
        ),
      );
    }

    return Sale(
      id: saleId,
      invoiceNumber: invoiceNumber,
      warehouseId: warehouseId,
      warehouseName: warehouseName,
      occurredAt: IsoDate.parseTimestamp(occurredAtIso),
      createdByUserId: createdByUserId,
      status: SaleStatus.posted,
      total: computed.total,
      createdAt: IsoDate.parseTimestamp(createdAtIso),
      lines: insertedLines,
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
    final row = await dao.getSaleRowById(saleId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }
    final status = SaleStatus.fromDbValue(row['status'] as String);
    if (status != SaleStatus.posted) {
      throw const ValidationFailure(
        message: 'لا يمكن تعديل فاتورة معكوسة أو غير معتمدة.',
        code: 'cannot_edit_non_posted_sale',
      );
    }

    final effectiveWarehouseId =
        warehouseId ?? (row['warehouse_id'] as int? ?? 1);
    final warehouseName = await _requireActiveWarehouse(
      effectiveWarehouseId,
      tx: tx,
    );
    final computed = await _validateAndComputeLines(lines, tx: tx);
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);

    final updatedCount = await dao.updateSaleHeader(
      saleId: saleId,
      warehouseId: effectiveWarehouseId,
      occurredAtIso: occurredAtIso,
      totalMinor: computed.total.minorAmount,
      tx: tx,
    );
    if (updatedCount != 1) {
      throw const ValidationFailure(
        message: 'لا يمكن تعديل فاتورة معكوسة أو غير معتمدة.',
        code: 'cannot_edit_non_posted_sale',
      );
    }

    await dao.deleteSaleLines(saleId, tx: tx);
    final insertedLines = <SaleLine>[];
    for (final item in computed.computedLines) {
      final lineId = await dao.insertSaleLine(
        saleId: saleId,
        productId: item.input.productId,
        quantityScaled: item.input.quantity.scaledValue,
        unitPriceMinor: item.input.unitPrice.minorAmount,
        lineTotalMinor: item.lineTotal.minorAmount,
        tx: tx,
      );
      insertedLines.add(
        SaleLine(
          id: lineId,
          saleId: saleId,
          productId: item.input.productId,
          quantity: item.input.quantity,
          unitPrice: item.input.unitPrice,
          lineTotal: item.lineTotal,
          productName: item.productName,
          unitName: item.unitName,
        ),
      );
    }

    return _mapSaleRow(
      row,
      overrideWarehouseId: effectiveWarehouseId,
      overrideWarehouseName: warehouseName,
      overrideOccurredAt: IsoDate.parseTimestamp(occurredAtIso),
      overrideTotal: computed.total,
      lines: insertedLines,
    );
  }

  @override
  Future<List<String>> syncSaleDocuments({
    required int saleId,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    required TransactionContext tx,
  }) async {
    var deletedPaths = const <String>[];
    if (removedDocumentIds.isNotEmpty) {
      deletedPaths = await documentsRepository.deleteByIdsForSource(
        sourceType: DocumentSourceType.sale,
        sourceId: saleId,
        documentIds: removedDocumentIds,
        tx: tx,
      );
    }
    if (addedDocuments.isNotEmpty) {
      await documentsRepository.saveAllForSource(
        sourceType: DocumentSourceType.sale,
        sourceId: saleId,
        drafts: addedDocuments,
        tx: tx,
      );
    }
    return deletedPaths;
  }

  @override
  Future<void> cleanupDocumentFiles(List<String> relativePaths) {
    return documentsRepository.cleanupCommittedFiles(relativePaths);
  }

  @override
  Future<Sale> markSaleReversed({
    required int saleId,
    required TransactionContext tx,
  }) async {
    final row = await dao.getSaleRowById(saleId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }

    final currentStatus = SaleStatus.fromDbValue(row['status'] as String);
    if (currentStatus == SaleStatus.reversed) {
      throw const AlreadyReversedFailure();
    }
    if (currentStatus != SaleStatus.posted) {
      throw const ValidationFailure(
        message: 'لا يمكن عكس فاتورة غير معتمدة.',
        code: 'sale_not_posted',
      );
    }

    await dao.updateSaleStatus(
      saleId: saleId,
      statusDbValue: SaleStatus.reversed.dbValue,
      tx: tx,
    );

    final lineRows = await dao.getSaleLinesWithNames(saleId, tx: tx);
    return _mapSaleRow(
      row,
      overrideStatus: SaleStatus.reversed,
      lines: lineRows.map(_mapSaleLineRow).toList(growable: false),
    );
  }

  @override
  Future<List<Sale>> getSales({
    SaleFilter? filter,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    String? dateStartIso;
    String? dateEndIso;

    if (filter?.date != null) {
      final bounds = IsoDate.localDayBounds(filter!.date!);
      dateStartIso = bounds.startInclusive;
      dateEndIso = bounds.endInclusive;
    } else {
      if (filter?.fromDate != null) {
        dateStartIso = IsoDate.localDayBounds(filter!.fromDate!).startInclusive;
      }
      if (filter?.toDate != null) {
        dateEndIso = IsoDate.localDayBounds(filter!.toDate!).endInclusive;
      }
    }

    final rows = await dao.getSales(
      searchQuery: filter?.searchQuery,
      dateStartIso: dateStartIso,
      dateEndIso: dateEndIso,
      statusDbValue: filter?.status?.dbValue,
      warehouseId: filter?.warehouseId,
      limit: limit,
      offset: offset,
      tx: tx,
    );

    return rows.map(_mapSaleRow).toList(growable: false);
  }

  @override
  Future<SaleDetails> getSaleDetails(
    int saleId, {
    TransactionContext? tx,
  }) async {
    final row = await dao.getSaleRowById(saleId, tx: tx);
    if (row == null) {
      throw const NotFoundFailure();
    }

    final lineRows = await dao.getSaleLinesWithNames(saleId, tx: tx);
    final lines = lineRows.map(_mapSaleLineRow).toList(growable: false);
    final sale = _mapSaleRow(row, lines: lines);
    final attachments = await documentsRepository.listBySource(
      sourceType: DocumentSourceType.sale,
      sourceId: saleId,
      tx: tx,
    );

    return SaleDetails(
      sale: sale,
      lines: lines,
      warehouseName: sale.warehouseName ?? 'المخزن الرئيسي',
      createdByDisplayName: row['created_by_display_name'] as String,
      attachment: attachments.isEmpty ? null : attachments.first,
      attachments: attachments,
    );
  }

  Sale _mapSaleRow(
    Map<String, Object?> row, {
    SaleStatus? overrideStatus,
    int? overrideWarehouseId,
    String? overrideWarehouseName,
    DateTime? overrideOccurredAt,
    Money? overrideTotal,
    List<SaleLine> lines = const <SaleLine>[],
  }) {
    return Sale(
      id: row['id'] as int,
      invoiceNumber: row['invoice_number'] as String?,
      warehouseId: overrideWarehouseId ?? (row['warehouse_id'] as int? ?? 1),
      warehouseName:
          overrideWarehouseName ?? (row['warehouse_name'] as String?),
      occurredAt:
          overrideOccurredAt ??
          IsoDate.parseTimestamp(row['occurred_at'] as String),
      createdByUserId: row['created_by'] as int,
      status: overrideStatus ?? SaleStatus.fromDbValue(row['status'] as String),
      total: overrideTotal ?? Money(row['total_minor'] as int),
      createdAt: IsoDate.parseTimestamp(row['created_at'] as String),
      lines: lines,
    );
  }

  SaleLine _mapSaleLineRow(Map<String, Object?> row) {
    return SaleLine(
      id: row['id'] as int,
      saleId: row['sale_id'] as int,
      productId: row['product_id'] as int,
      quantity: ScaledQuantity(row['quantity'] as int),
      unitPrice: Money(row['unit_price_minor'] as int),
      lineTotal: Money(row['line_total_minor'] as int),
      productName: row['product_name'] as String?,
      unitName: row['unit_name'] as String?,
    );
  }
}
