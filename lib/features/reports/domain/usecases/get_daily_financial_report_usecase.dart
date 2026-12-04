import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/daily_financial_report.dart';
import '../repositories/reports_repository.dart';

/// Loads [DailyFinancialReport] for a given local calendar date.
class GetDailyFinancialReportUseCase {
  const GetDailyFinancialReportUseCase(this._repository);

  final ReportsRepository _repository;

  Future<DailyFinancialReport> call(DateTime date, {TransactionContext? tx}) {
    final localDate = IsoDate.formatDate(date);
    return _repository.getDailyFinancialReport(localDate, tx: tx);
  }
}
