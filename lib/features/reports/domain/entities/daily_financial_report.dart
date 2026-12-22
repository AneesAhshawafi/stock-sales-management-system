import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';

import 'report_product_balance.dart';
import 'report_product_type_filter.dart';

/// Line item snapshot belonging to a sale entry in [DailyFinancialReport].
class ReportSaleLine {
  const ReportSaleLine({
    required this.productId,
    required this.productName,
    required this.unitName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  final int productId;
  final String productName;
  final String unitName;
  final ScaledQuantity quantity;
  final Money unitPrice;
  final Money lineTotal;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReportSaleLine &&
          other.productId == productId &&
          other.productName == productName &&
          other.unitName == unitName &&
          other.quantity == quantity &&
          other.unitPrice == unitPrice &&
          other.lineTotal == lineTotal;

  @override
  int get hashCode => Object.hash(
    productId,
    productName,
    unitName,
    quantity,
    unitPrice,
    lineTotal,
  );
}

/// A single chronological financial operation for a specific local day/period.
class DailyFinancialEntry {
  const DailyFinancialEntry({
    required this.id,
    required this.occurredAt,
    required this.transactionType,
    required this.direction,
    required this.status,
    required this.description,
    required this.amount,
    required this.balanceBefore,
    required this.balanceAfter,
    required this.operatorName,
    this.invoiceNumber,
    this.saleId,
    this.saleLines = const <ReportSaleLine>[],
    this.attachmentRelativePath,
    this.attachmentRelativePaths = const <String>[],
  });

  final int id;
  final DateTime occurredAt;
  final CashTransactionType transactionType;
  final CashDirection direction;
  final CashTransactionStatus status;
  final String description;
  final Money amount;
  final Money balanceBefore;
  final Money balanceAfter;
  final String operatorName;
  final String? invoiceNumber;
  final int? saleId;
  final List<ReportSaleLine> saleLines;
  final String? attachmentRelativePath;
  final List<String> attachmentRelativePaths;

  List<String> get effectiveAttachmentPaths {
    final cleaned = attachmentRelativePaths
        .where((path) => path.trim().isNotEmpty)
        .toList(growable: false);
    if (cleaned.isNotEmpty) {
      return cleaned;
    }
    final single = attachmentRelativePath?.trim();
    if (single != null && single.isNotEmpty) {
      return <String>[single];
    }
    return const <String>[];
  }

  bool get hasAttachment => effectiveAttachmentPaths.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyFinancialEntry &&
          other.id == id &&
          other.occurredAt == occurredAt &&
          other.transactionType == transactionType &&
          other.direction == direction &&
          other.status == status &&
          other.description == description &&
          other.amount == amount &&
          other.balanceBefore == balanceBefore &&
          other.balanceAfter == balanceAfter &&
          other.operatorName == operatorName &&
          other.invoiceNumber == invoiceNumber &&
          other.saleId == saleId &&
          _listEquals(other.saleLines, saleLines) &&
          other.attachmentRelativePath == attachmentRelativePath &&
          _listEquals(other.attachmentRelativePaths, attachmentRelativePaths);

  @override
  int get hashCode => Object.hash(
    id,
    occurredAt,
    transactionType,
    direction,
    status,
    description,
    amount,
    balanceBefore,
    balanceAfter,
    operatorName,
    invoiceNumber,
    saleId,
    Object.hashAll(saleLines),
    attachmentRelativePath,
    Object.hashAll(attachmentRelativePaths),
  );
}

/// Financial Report (`التقرير المالي اليومي` / period report) supporting optional
/// `[date]..[toDate]` ranges, product filtering, and ending product stock stats.
class DailyFinancialReport {
  const DailyFinancialReport({
    required this.date,
    required this.currency,
    required this.openingDayBalance,
    required this.entries,
    required this.closingBalance,
    this.toDate,
    this.warehouseName,
    this.filteredProductIds = const <int>{},
    this.productTypeFilter = ReportProductTypeFilter.all,
    this.endingProductBalances = const <ReportProductBalance>[],
  });

  /// Start local calendar date formatted as `YYYY-MM-DD`.
  final String date;

  /// Optional inclusive end date (`YYYY-MM-DD`). When `null` or equal to
  /// [date], represents a single-day report.
  final String? toDate;

  /// Currency code (defaults to `YER`).
  final String currency;

  /// Cashbox balance immediately before the first operation of [date].
  final Money openingDayBalance;

  /// Operations ordered deterministically by `(occurred_at ASC, id ASC)`.
  final List<DailyFinancialEntry> entries;

  /// Cashbox balance after the last operation of the period.
  final Money closingBalance;

  /// Optional warehouse name used for ending stock stats.
  final String? warehouseName;

  /// Selected product IDs when filtered to specific products.
  final Set<int> filteredProductIds;

  /// Selected product category scope for ending stock statistics.
  final ReportProductTypeFilter productTypeFilter;

  /// Remaining stock balance as of [effectiveEndDate] for products included in
  /// or targeted by the report.
  final List<ReportProductBalance> endingProductBalances;

  String get effectiveEndDate => toDate ?? date;

  bool get isSingleDay => toDate == null || toDate == date;

  bool get isProductFiltered => filteredProductIds.isNotEmpty;

  String get periodLabel =>
      isSingleDay ? date : 'من $date إلى $effectiveEndDate';

  Money get totalIncoming {
    var sum = Money.zero;
    for (final entry in entries) {
      if (entry.direction == CashDirection.inDirection) {
        sum = sum + entry.amount;
      }
    }
    return sum;
  }

  Money get totalOutgoing {
    var sum = Money.zero;
    for (final entry in entries) {
      if (entry.direction == CashDirection.outDirection) {
        sum = sum + entry.amount;
      }
    }
    return sum;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailyFinancialReport &&
          other.date == date &&
          other.toDate == toDate &&
          other.currency == currency &&
          other.openingDayBalance == openingDayBalance &&
          _listEquals(other.entries, entries) &&
          other.closingBalance == closingBalance &&
          other.warehouseName == warehouseName &&
          _setEquals(other.filteredProductIds, filteredProductIds) &&
          other.productTypeFilter == productTypeFilter &&
          _listEquals(other.endingProductBalances, endingProductBalances);

  @override
  int get hashCode => Object.hash(
    date,
    toDate,
    currency,
    openingDayBalance,
    Object.hashAll(entries),
    closingBalance,
    warehouseName,
    Object.hashAll(filteredProductIds),
    productTypeFilter,
    Object.hashAll(endingProductBalances),
  );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _setEquals<T>(Set<T> a, Set<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  return a.containsAll(b);
}
