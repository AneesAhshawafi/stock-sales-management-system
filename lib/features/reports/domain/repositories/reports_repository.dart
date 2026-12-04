import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/daily_financial_report.dart';
import '../entities/daily_inventory_report.dart';

/// Read-only query contract for generating daily financial and inventory reports.
abstract interface class ReportsRepository {
  /// Builds the [DailyFinancialReport] for [localDate] (`YYYY-MM-DD`).
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    TransactionContext? tx,
  });

  /// Builds the [DailyInventoryReport] for [localDate] (`YYYY-MM-DD`).
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    TransactionContext? tx,
  });
}
