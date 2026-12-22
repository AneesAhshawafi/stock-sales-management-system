import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/daily_financial_report.dart';
import '../entities/report_product_type_filter.dart';
import '../repositories/reports_repository.dart';

/// Loads [DailyFinancialReport] for a single local date or `[date]..[toDate]`
/// period, with optional product/warehouse filters and ending stock stats.
class GetDailyFinancialReportUseCase {
  const GetDailyFinancialReportUseCase(this._repository);

  final ReportsRepository _repository;

  Future<DailyFinancialReport> call(
    DateTime date, {
    DateTime? toDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    int? statsWarehouseId,
    TransactionContext? tx,
  }) {
    final fromLocal = IsoDate.formatDate(date);
    final toLocal = toDate == null ? fromLocal : IsoDate.formatDate(toDate);
    if (toLocal.compareTo(fromLocal) < 0) {
      throw const ValidationFailure(
        message: 'يجب أن يكون تاريخ البداية قبل أو مساوياً لتاريخ النهاية.',
        code: 'invalid_date_range',
      );
    }

    return _repository.getDailyFinancialReport(
      fromLocal,
      toLocalDate: toLocal == fromLocal ? null : toLocal,
      warehouseId: warehouseId,
      productIds: productIds,
      productTypeFilter: productTypeFilter,
      statsWarehouseId: statsWarehouseId,
      tx: tx,
    );
  }
}
