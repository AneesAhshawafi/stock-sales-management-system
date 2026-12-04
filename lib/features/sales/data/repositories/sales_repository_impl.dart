import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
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
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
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

    final productIds = lines.map((l) => l.productId).toList(growable: false);
    final productsById = await dao.getProductsByIds(productIds, tx: tx);

    var total = Money.zero;
    final computedLines =
        <
          ({
            SaleLineInput input,
            Money lineTotal,
            String productName,
            String unitName,
          })
        >[];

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
      occurredAtIso: occurredAtIso,
      createdByUserId: createdByUserId,
      statusDbValue: SaleStatus.posted.dbValue,
      totalMinor: total.minorAmount,
      createdAtIso: createdAtIso,
      tx: tx,
    );

    final insertedLines = <SaleLine>[];
    for (final item in computedLines) {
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
      occurredAt: IsoDate.parseTimestamp(occurredAtIso),
      createdByUserId: createdByUserId,
      status: SaleStatus.posted,
      total: total,
      createdAt: IsoDate.parseTimestamp(createdAtIso),
      lines: insertedLines,
    );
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
    final attachment = await documentsRepository.getBySource(
      sourceType: DocumentSourceType.sale,
      sourceId: saleId,
      tx: tx,
    );

    return SaleDetails(
      sale: sale,
      lines: lines,
      createdByDisplayName: row['created_by_display_name'] as String,
      attachment: attachment,
    );
  }

  Sale _mapSaleRow(
    Map<String, Object?> row, {
    SaleStatus? overrideStatus,
    List<SaleLine> lines = const <SaleLine>[],
  }) {
    return Sale(
      id: row['id'] as int,
      invoiceNumber: row['invoice_number'] as String?,
      occurredAt: IsoDate.parseTimestamp(row['occurred_at'] as String),
      createdByUserId: row['created_by'] as int,
      status: overrideStatus ?? SaleStatus.fromDbValue(row['status'] as String),
      total: Money(row['total_minor'] as int),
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
