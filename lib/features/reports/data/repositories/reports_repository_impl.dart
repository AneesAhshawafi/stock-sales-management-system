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
import '../../domain/repositories/reports_repository.dart';
import '../datasources/reports_dao.dart';

/// SQLite-backed [ReportsRepository] computing exact chronological cashbox
/// balances and aggregated daily inventory movements.
class ReportsRepositoryImpl implements ReportsRepository {
  const ReportsRepositoryImpl(this._dao);

  final ReportsDao _dao;

  @override
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    final parsedDate = IsoDate.parseDate(localDate);
    final bounds = IsoDate.localDayBounds(parsedDate);

    final currency = await _dao.getCurrency(tx: tx);
    final openingMinor = await _dao.queryCashBalanceBefore(
      bounds.startInclusive,
      tx: tx,
    );
    final openingBalance = Money(openingMinor);

    final rawEntries = await _dao.queryFinancialEntriesForDay(
      startInclusive: bounds.startInclusive,
      endInclusive: bounds.endInclusive,
      tx: tx,
    );

    final saleIds = rawEntries
        .map((row) => row['sale_id'] as int?)
        .whereType<int>()
        .toSet()
        .toList();
    final rawSaleLines = await _dao.querySaleLinesBySaleIds(saleIds, tx: tx);
    final linesBySaleId = <int, List<ReportSaleLine>>{};
    for (final row in rawSaleLines) {
      final saleId = row['sale_id'] as int;
      linesBySaleId
          .putIfAbsent(saleId, () => <ReportSaleLine>[])
          .add(
            ReportSaleLine(
              productId: row['product_id'] as int,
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
      final type = CashTransactionType.fromDbValue(
        row['transaction_type'] as String,
      );
      final direction = CashDirection.fromDbValue(row['direction'] as String);
      final status = CashTransactionStatus.fromDbValue(row['status'] as String);
      final amount = Money(row['amount_minor'] as int);
      final saleId = row['sale_id'] as int?;
      final invoiceNumber = (row['invoice_number'] as String?)?.trim();
      final rawDescription = (row['description'] as String?)?.trim();

      final description = (rawDescription != null && rawDescription.isNotEmpty)
          ? rawDescription
          : (invoiceNumber != null && invoiceNumber.isNotEmpty
                ? '${type.arabicLabel} ($invoiceNumber)'
                : type.arabicLabel);

      final balanceBefore = runningBalance;
      final balanceAfter = direction == CashDirection.inDirection
          ? runningBalance + amount
          : runningBalance - amount;
      runningBalance = balanceAfter;

      entries.add(
        DailyFinancialEntry(
          id: row['id'] as int,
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
          saleLines: saleId == null
              ? const <ReportSaleLine>[]
              : List<ReportSaleLine>.unmodifiable(
                  linesBySaleId[saleId] ?? const <ReportSaleLine>[],
                ),
          attachmentRelativePath: row['attachment_relative_path'] as String?,
        ),
      );
    }

    return DailyFinancialReport(
      date: IsoDate.formatDate(parsedDate),
      currency: currency,
      openingDayBalance: openingBalance,
      entries: List<DailyFinancialEntry>.unmodifiable(entries),
      closingBalance: runningBalance,
    );
  }

  @override
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    final parsedDate = IsoDate.parseDate(localDate);
    final bounds = IsoDate.localDayBounds(parsedDate);

    final nonSaleRows = await _dao.queryNonSaleStockMovementsForDay(
      startInclusive: bounds.startInclusive,
      endInclusive: bounds.endInclusive,
      tx: tx,
    );
    final aggregatedSaleRows = await _dao.queryAggregatedSaleMovementsForDay(
      startInclusive: bounds.startInclusive,
      endInclusive: bounds.endInclusive,
      tx: tx,
    );

    final entries = <DailyInventoryEntry>[];

    for (final row in nonSaleRows) {
      final movementType = StockMovementType.fromDbValue(
        row['movement_type'] as String,
      );
      final direction = MovementDirection.fromDbValue(
        row['direction'] as String,
      );
      final lineDesc = (row['line_description'] as String?)?.trim();
      final movementDesc = (row['movement_description'] as String?)?.trim();
      final docNumber = (row['document_number'] as String?)?.trim();

      final description = (lineDesc != null && lineDesc.isNotEmpty)
          ? lineDesc
          : (movementDesc != null && movementDesc.isNotEmpty
                ? movementDesc
                : movementType.arabicLabel);

      final sourceLabel = (docNumber != null && docNumber.isNotEmpty)
          ? '${movementType.arabicLabel} ($docNumber)'
          : movementType.arabicLabel;

      entries.add(
        DailyInventoryEntry(
          movementId: row['movement_id'] as int,
          occurredAt: IsoDate.parseTimestamp(row['occurred_at'] as String),
          productId: row['product_id'] as int,
          productName: row['product_name'] as String,
          unitName: row['unit_name'] as String,
          movementType: movementType,
          direction: direction,
          quantity: ScaledQuantity(row['quantity'] as int),
          description: description,
          sourceLabel: sourceLabel,
          operatorName: row['operator_name'] as String,
          attachmentRelativePath: row['attachment_relative_path'] as String?,
        ),
      );
    }

    for (final row in aggregatedSaleRows) {
      final operatorName = row['operator_name'] as String;
      final firstOccurredAt = row['first_occurred_at'] as String?;
      entries.add(
        DailyInventoryEntry(
          movementId: null,
          occurredAt: firstOccurredAt == null
              ? null
              : IsoDate.parseTimestamp(firstOccurredAt),
          productId: row['product_id'] as int,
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

    return DailyInventoryReport(
      date: IsoDate.formatDate(parsedDate),
      entries: List<DailyInventoryEntry>.unmodifiable(entries),
    );
  }
}
