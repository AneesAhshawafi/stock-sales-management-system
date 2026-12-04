import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';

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

/// A single chronological financial operation for a specific local day.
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

  bool get hasAttachment =>
      attachmentRelativePath != null &&
      attachmentRelativePath!.trim().isNotEmpty;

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
          other.attachmentRelativePath == attachmentRelativePath;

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
  );
}

/// Daily Financial Report (`التقرير المالي اليومي`) for a single local date.
class DailyFinancialReport {
  const DailyFinancialReport({
    required this.date,
    required this.currency,
    required this.openingDayBalance,
    required this.entries,
    required this.closingBalance,
  });

  /// Local calendar date formatted as `YYYY-MM-DD`.
  final String date;

  /// Currency code (defaults to `YER`).
  final String currency;

  /// Cashbox balance immediately before the first operation of [date].
  final Money openingDayBalance;

  /// Operations for [date], ordered deterministically by `(occurred_at ASC, id ASC)`.
  final List<DailyFinancialEntry> entries;

  /// Cashbox balance after the last operation of [date] (equals [openingDayBalance]
  /// when [entries] is empty).
  final Money closingBalance;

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
          other.currency == currency &&
          other.openingDayBalance == openingDayBalance &&
          _listEquals(other.entries, entries) &&
          other.closingBalance == closingBalance;

  @override
  int get hashCode => Object.hash(
    date,
    currency,
    openingDayBalance,
    Object.hashAll(entries),
    closingBalance,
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
