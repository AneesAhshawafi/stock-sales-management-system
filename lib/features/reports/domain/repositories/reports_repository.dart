import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/daily_financial_report.dart';
import '../entities/daily_inventory_report.dart';

/// Read-only query contract for generating financial and inventory reports.
abstract interface class ReportsRepository {
  /// Builds [DailyFinancialReport] for `[localDate]..[toLocalDate]` (inclusive),
  /// optionally filtered by [productIds] and [warehouseId], with ending stock
  /// stats evaluated in [statsWarehouseId] (or default/all).
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    int? statsWarehouseId,
    TransactionContext? tx,
  });

  /// Builds [DailyInventoryReport] for `[localDate]..[toLocalDate]` (inclusive),
  /// optionally scoped to [warehouseId] and [productIds].
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    TransactionContext? tx,
  });
}
