import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_product_balance.dart';
import '../../domain/entities/report_product_type_filter.dart';
import '../../domain/repositories/reports_repository.dart';
import '../datasources/reports_dao.dart';

/// SQLite-backed [ReportsRepository] computing chronological financial/sales
/// reports, aggregated inventory movements, multi-image attachments, and
/// time-accurate ending stock balances per warehouse.
class ReportsRepositoryImpl implements ReportsRepository {
  const ReportsRepositoryImpl(this._dao);

  final ReportsDao _dao;

  @override
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    int? statsWarehouseId,
    TransactionContext? tx,
  }) async {
    final parsedFrom = IsoDate.parseDate(localDate);
    final parsedTo = toLocalDate == null
        ? parsedFrom
        : IsoDate.parseDate(toLocalDate);
    final startInclusive = IsoDate.localDayBounds(parsedFrom).startInclusive;
    final endInclusive = IsoDate.localDayBounds(parsedTo).endInclusive;

    final currency = await _dao.getCurrency(tx: tx);
    final isProductFiltered = productIds.isNotEmpty;
    final isWarehouseFiltered = warehouseId != null;

    final openingMinor = (isProductFiltered || isWarehouseFiltered)
        ? 0
        : await _dao.queryCashBalanceBefore(startInclusive, tx: tx);
    final openingBalance = Money(openingMinor);

    final rawEntries = await _dao.queryFinancialEntriesForDay(
      startInclusive: startInclusive,
      endInclusive: endInclusive,
      warehouseId: warehouseId,
      tx: tx,
    );

    final cashTxIds = <int>[];
    final saleIds = <int>[];
    for (final row in rawEntries) {
      cashTxIds.add(row['id'] as int);
      final sId = row['sale_id'] as int?;
      if (sId != null) saleIds.add(sId);
    }

    final rawSaleLines = await _dao.querySaleLinesBySaleIds(saleIds, tx: tx);
    final docs = await _dao.queryDocumentsForFinancialEntries(
      cashTransactionIds: cashTxIds,
      saleIds: saleIds,
      tx: tx,
    );

    final linesBySaleId = <int, List<ReportSaleLine>>{};
    for (final row in rawSaleLines) {
      final saleId = row['sale_id'] as int;
      final pId = row['product_id'] as int;
      final stockProductId = (row['stock_product_id'] as int?) ?? pId;
      if (isProductFiltered &&
          !productIds.contains(pId) &&
          !productIds.contains(stockProductId)) {
        continue;
      }
      linesBySaleId
          .putIfAbsent(saleId, () => <ReportSaleLine>[])
          .add(
            ReportSaleLine(
              productId: pId,
              productName: row['product_name'] as String,
              unitName: row['unit_name'] as String,
              quantity: ScaledQuantity(row['quantity'] as int),
              unitPrice: Money(row['unit_price_minor'] as int),
              lineTotal: Money(row['line_total_minor'] as int),
            ),
          );
    }

    var runningBalance = openingBalance;
    final entries = <DailyFinancialEntry>[];

    for (final row in rawEntries) {
      final id = row['id'] as int;
      final type = CashTransactionType.fromDbValue(
        row['transaction_type'] as String,
      );
      final direction = CashDirection.fromDbValue(row['direction'] as String);
      final status = CashTransactionStatus.fromDbValue(row['status'] as String);
      final saleId = row['sale_id'] as int?;
      final matchingSaleLines = saleId == null
          ? const <ReportSaleLine>[]
          : List<ReportSaleLine>.unmodifiable(
              linesBySaleId[saleId] ?? const <ReportSaleLine>[],
            );

      if (isProductFiltered && (saleId == null || matchingSaleLines.isEmpty)) {
        continue;
      }

      final Money amount;
      if (isProductFiltered) {
        var lineSum = Money.zero;
        for (final line in matchingSaleLines) {
          lineSum = lineSum + line.lineTotal;
        }
        amount = lineSum;
      } else {
        amount = Money(row['amount_minor'] as int);
      }

      final invoiceNumber = (row['invoice_number'] as String?)?.trim();
      final rawDescription = (row['description'] as String?)?.trim();
      final String description;
      if (type == CashTransactionType.sale && matchingSaleLines.isNotEmpty) {
        // Group sold lines by (product, unit price) so that the same product
        // sold at different prices appears once per price with summed quantity.
        final grouped = <String, ({ReportSaleLine first, int scaled})>{};
        for (final line in matchingSaleLines) {
          final key = '${line.productId}|${line.unitPrice.minorAmount}';
          final existing = grouped[key];
          grouped[key] = (
            first: existing?.first ?? line,
            scaled: (existing?.scaled ?? 0) + line.quantity.scaledValue,
          );
        }
        description = grouped.values
            .map((group) {
              final line = group.first;
              final unit = line.unitName.trim();
              final unitSuffix = unit.isEmpty ? '' : ' $unit';
              final qty = ScaledQuantity(group.scaled).toDisplayString();
              return '${line.productName} ($qty$unitSuffix بسعر ${line.unitPrice.format()})';
            })
            .join('، ');
      } else if (rawDescription != null && rawDescription.isNotEmpty) {
        description = rawDescription;
      } else if (invoiceNumber != null && invoiceNumber.isNotEmpty) {
        description = '${type.arabicLabel} ($invoiceNumber)';
      } else {
        description = type.arabicLabel;
      }

      final balanceBefore = runningBalance;
      final balanceAfter = direction == CashDirection.inDirection
          ? runningBalance + amount
          : runningBalance - amount;
      runningBalance = balanceAfter;

      final combinedPaths = <String>[
        ...?docs.byCashTxId[id],
        if (saleId != null) ...?docs.bySaleId[saleId],
      ];

      entries.add(
        DailyFinancialEntry(
          id: id,
          occurredAt: IsoDate.parseTimestamp(row['occurred_at'] as String),
          transactionType: type,
          direction: direction,
          status: status,
          description: description,
          amount: amount,
          balanceBefore: balanceBefore,
          balanceAfter: balanceAfter,
          operatorName: row['operator_name'] as String,
          invoiceNumber: invoiceNumber,
          saleId: saleId,
          saleLines: matchingSaleLines,
          attachmentRelativePath: combinedPaths.isEmpty
              ? null
              : combinedPaths.first,
          attachmentRelativePaths: List<String>.unmodifiable(combinedPaths),
        ),
      );
    }

    final effectiveStatsWarehouseId = statsWarehouseId ?? warehouseId;
    final statsWarehouseName = await _dao.getWarehouseName(
      effectiveStatsWarehouseId,
      tx: tx,
    );
    // When specific productIds are not picked, pass productTypeFilter so "الكل"
    // includes ALL active main products (saleable + consumable), while
    // saleableOnly / consumableOnly restrict ending balances to that category.
    final endingRows = await _dao.queryEndingStockBalancesAsOf(
      endInclusive: endInclusive,
      warehouseId: effectiveStatsWarehouseId,
      targetProductIds: productIds,
      productTypeDbValue: productTypeFilter.dbProductType,
      tx: tx,
    );
    final endingBalances = endingRows
        .map(
          (row) => ReportProductBalance(
            productId: row['product_id'] as int,
            productName: row['product_name'] as String,
            unitName: row['unit_name'] as String,
            remainingBalance: ScaledQuantity(row['balance_scaled'] as int),
            warehouseId: effectiveStatsWarehouseId,
            warehouseName: statsWarehouseName,
          ),
        )
        .toList(growable: false);

    final formattedFrom = IsoDate.formatDate(parsedFrom);
    final formattedTo = IsoDate.formatDate(parsedTo);

    return DailyFinancialReport(
      date: formattedFrom,
      toDate: formattedTo == formattedFrom ? null : formattedTo,
      currency: currency,
      openingDayBalance: openingBalance,
      // Present newest entries first while preserving chronological running balances.
      entries: List<DailyFinancialEntry>.unmodifiable(entries.reversed),
      closingBalance: runningBalance,
      warehouseName: statsWarehouseName,
      filteredProductIds: Set<int>.unmodifiable(productIds),
      productTypeFilter: productTypeFilter,
      endingProductBalances: List<ReportProductBalance>.unmodifiable(
        endingBalances,
      ),
    );
  }

  @override
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    TransactionContext? tx,
  }) async {
    final parsedFrom = IsoDate.parseDate(localDate);
    final parsedTo = toLocalDate == null
        ? parsedFrom
        : IsoDate.parseDate(toLocalDate);
    final startInclusive = IsoDate.localDayBounds(parsedFrom).startInclusive;
    final endInclusive = IsoDate.localDayBounds(parsedTo).endInclusive;

    final nonSaleRows = await _dao.queryNonSaleStockMovementsForDay(
      startInclusive: startInclusive,
      endInclusive: endInclusive,
      warehouseId: warehouseId,
      productIds: productIds,
      productTypeDbValue: productTypeFilter.dbProductType,
      tx: tx,
    );
    final aggregatedSaleRows = await _dao.queryAggregatedSaleMovementsForDay(
      startInclusive: startInclusive,
      endInclusive: endInclusive,
      warehouseId: warehouseId,
      productIds: productIds,
      productTypeDbValue: productTypeFilter.dbProductType,
      tx: tx,
    );

    final movementIds = nonSaleRows
        .map((row) => row['movement_id'] as int)
        .toList(growable: false);
    final docsByMovement = await _dao.queryDocumentsForMovements(
      movementIds,
      tx: tx,
    );

    final entries = <DailyInventoryEntry>[];

    for (final row in nonSaleRows) {
      final movementId = row['movement_id'] as int;
      final productId = row['product_id'] as int;

      final movementType = StockMovementType.fromDbValue(
        row['movement_type'] as String,
      );
      final rawDirection = MovementDirection.fromDbValue(
        row['direction'] as String,
      );
      final targetWarehouseId = row['target_warehouse_id'] as int?;
      final srcWarehouseName =
          (row['warehouse_name'] as String?) ?? 'المخزن الرئيسي';
      final targetWarehouseName = row['target_warehouse_name'] as String?;

      final isIncomingToScopedWarehouse =
          warehouseId != null && targetWarehouseId == warehouseId;
      final effectiveDirection = isIncomingToScopedWarehouse
          ? rawDirection.opposite
          : rawDirection;

      final lineDesc = (row['line_description'] as String?)?.trim();
      final movementDesc = (row['movement_description'] as String?)?.trim();
      final docNumber = (row['document_number'] as String?)?.trim();
      final operatorName = row['operator_name'] as String;

      String description;
      if (lineDesc != null && lineDesc.isNotEmpty) {
        description = lineDesc;
      } else if (movementDesc != null && movementDesc.isNotEmpty) {
        description = movementDesc;
      } else if (targetWarehouseName != null) {
        description = isIncomingToScopedWarehouse
            ? 'تحويل مخزني وارد من $srcWarehouseName'
            : 'تحويل مخزني صادر إلى $targetWarehouseName';
      } else {
        description = movementType.arabicLabel;
      }

      if (targetWarehouseName != null && warehouseId == null) {
        description =
            '$description (من $srcWarehouseName إلى $targetWarehouseName)';
      }
      if (movementType == StockMovementType.transfer) {
        description = '$description • مع $operatorName';
      }

      final sourceLabel = (docNumber != null && docNumber.isNotEmpty)
          ? '${movementType.arabicLabel} ($docNumber)'
          : movementType.arabicLabel;

      final paths = docsByMovement[movementId] ?? const <String>[];

      entries.add(
        DailyInventoryEntry(
          movementId: movementId,
          occurredAt: IsoDate.parseTimestamp(row['occurred_at'] as String),
          productId: productId,
          productName: row['product_name'] as String,
          unitName: row['unit_name'] as String,
          movementType: movementType,
          direction: effectiveDirection,
          quantity: ScaledQuantity(row['quantity'] as int),
          description: description,
          sourceLabel: sourceLabel,
          operatorName: operatorName,
          warehouseName: isIncomingToScopedWarehouse
              ? targetWarehouseName
              : srcWarehouseName,
          attachmentRelativePath: paths.isEmpty ? null : paths.first,
          attachmentRelativePaths: List<String>.unmodifiable(paths),
        ),
      );
    }

    for (final row in aggregatedSaleRows) {
      final productId = row['product_id'] as int;
      final operatorName = row['operator_name'] as String;
      final latestOccurredAt = row['latest_occurred_at'] as String?;
      entries.add(
        DailyInventoryEntry(
          movementId: null,
          occurredAt: latestOccurredAt == null
              ? null
              : IsoDate.parseTimestamp(latestOccurredAt),
          productId: productId,
          productName: row['product_name'] as String,
          unitName: row['unit_name'] as String,
          movementType: StockMovementType.sale,
          direction: MovementDirection.outDirection,
          quantity: ScaledQuantity(row['total_quantity'] as int),
          description: 'مبيعات ($operatorName)',
          sourceLabel: StockMovementType.sale.arabicLabel,
          operatorName: operatorName,
          attachmentRelativePath: null,
        ),
      );
    }

    // Order inventory entries newest-first (occurredAt DESC, movementId DESC).
    entries.sort((a, b) {
      final aTime = a.occurredAt;
      final bTime = b.occurredAt;
      if (aTime != null && bTime != null) {
        final timeCmp = bTime.compareTo(aTime);
        if (timeCmp != 0) return timeCmp;
      } else if (aTime != null) {
        return -1;
      } else if (bTime != null) {
        return 1;
      }
      final aId = a.movementId ?? -1;
      final bId = b.movementId ?? -1;
      final idCmp = bId.compareTo(aId);
      if (idCmp != 0) return idCmp;
      return a.productName.compareTo(b.productName);
    });

    final scopedWarehouseName = await _dao.getWarehouseName(
      warehouseId,
      tx: tx,
    );
    // When specific productIds are not picked, pass productTypeFilter so "الكل"
    // includes ALL active main products (saleable + consumable), while
    // saleableOnly / consumableOnly restrict ending balances to that category.
    final endingRows = await _dao.queryEndingStockBalancesAsOf(
      endInclusive: endInclusive,
      warehouseId: warehouseId,
      targetProductIds: productIds,
      productTypeDbValue: productTypeFilter.dbProductType,
      tx: tx,
    );
    final endingBalances = endingRows
        .map(
          (row) => ReportProductBalance(
            productId: row['product_id'] as int,
            productName: row['product_name'] as String,
            unitName: row['unit_name'] as String,
            remainingBalance: ScaledQuantity(row['balance_scaled'] as int),
            warehouseId: warehouseId,
            warehouseName: scopedWarehouseName,
          ),
        )
        .toList(growable: false);

    final formattedFrom = IsoDate.formatDate(parsedFrom);
    final formattedTo = IsoDate.formatDate(parsedTo);

    return DailyInventoryReport(
      date: formattedFrom,
      toDate: formattedTo == formattedFrom ? null : formattedTo,
      warehouseName: scopedWarehouseName,
      filteredProductIds: Set<int>.unmodifiable(productIds),
      productTypeFilter: productTypeFilter,
      endingProductBalances: List<ReportProductBalance>.unmodifiable(
        endingBalances,
      ),
      entries: List<DailyInventoryEntry>.unmodifiable(entries),
    );
  }
}
