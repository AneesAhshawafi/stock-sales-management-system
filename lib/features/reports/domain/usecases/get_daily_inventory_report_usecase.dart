import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/daily_inventory_report.dart';
import '../repositories/reports_repository.dart';

/// Loads [DailyInventoryReport] for a given local calendar date.
class GetDailyInventoryReportUseCase {
  const GetDailyInventoryReportUseCase(this._repository);

  final ReportsRepository _repository;

  Future<DailyInventoryReport> call(DateTime date, {TransactionContext? tx}) {
    final localDate = IsoDate.formatDate(date);
    return _repository.getDailyInventoryReport(localDate, tx: tx);
  }
}
