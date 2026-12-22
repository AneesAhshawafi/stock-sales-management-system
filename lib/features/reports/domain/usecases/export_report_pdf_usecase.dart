import 'dart:typed_data';

import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';

import '../entities/daily_financial_report.dart';
import '../entities/daily_inventory_report.dart';
import '../entities/report_product_type_filter.dart';
import '../entities/report_type.dart';
import '../repositories/pdf_export_gateway.dart';
import '../repositories/reports_repository.dart';

/// Generates PDF bytes for a report and optionally triggers sharing.
class ExportReportPdfUseCase {
  const ExportReportPdfUseCase({
    required this._repository,
    required this._pdfExportGateway,
  });

  final ReportsRepository _repository;
  final PdfExportGateway _pdfExportGateway;

  /// Fetches the report for `[date]..[toDate]` and [type], generates PDF
  /// bytes, and shares if [share] is true.
  Future<Uint8List> call({
    required DateTime date,
    DateTime? toDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    int? statsWarehouseId,
    required ReportType type,
    bool share = true,
  }) async {
    final fromLocal = IsoDate.formatDate(date);
    final toLocal = toDate == null ? fromLocal : IsoDate.formatDate(toDate);
    if (toLocal.compareTo(fromLocal) < 0) {
      throw const ValidationFailure(
        message: 'يجب أن يكون تاريخ البداية قبل أو مساوياً لتاريخ النهاية.',
        code: 'invalid_date_range',
      );
    }

    switch (type) {
      case ReportType.dailyFinancial:
        final report = await _repository.getDailyFinancialReport(
          fromLocal,
          toLocalDate: toLocal == fromLocal ? null : toLocal,
          warehouseId: warehouseId,
          productIds: productIds,
          productTypeFilter: productTypeFilter,
          statsWarehouseId: statsWarehouseId,
        );
        return exportFinancialReport(report, share: share);
      case ReportType.dailyInventory:
        final report = await _repository.getDailyInventoryReport(
          fromLocal,
          toLocalDate: toLocal == fromLocal ? null : toLocal,
          warehouseId: warehouseId,
          productIds: productIds,
          productTypeFilter: productTypeFilter,
        );
        return exportInventoryReport(report, share: share);
    }
  }

  /// Generates PDF bytes from an already-loaded [DailyFinancialReport].
  Future<Uint8List> exportFinancialReport(
    DailyFinancialReport report, {
    bool share = true,
  }) async {
    final bytes = await _pdfExportGateway.generateFinancialReportPdf(report);
    if (share) {
      final fileDateSuffix = report.isSingleDay
          ? report.date
          : '${report.date}_to_${report.effectiveEndDate}';
      await _pdfExportGateway.sharePdf(
        bytes: bytes,
        fileName: 'financial_report_$fileDateSuffix.pdf',
        subject:
            '${ReportType.dailyFinancial.arabicTitle} - ${report.periodLabel}',
      );
    }
    return bytes;
  }

  /// Generates PDF bytes from an already-loaded [DailyInventoryReport].
  Future<Uint8List> exportInventoryReport(
    DailyInventoryReport report, {
    bool share = true,
  }) async {
    final bytes = await _pdfExportGateway.generateInventoryReportPdf(report);
    if (share) {
      final fileDateSuffix = report.isSingleDay
          ? report.date
          : '${report.date}_to_${report.effectiveEndDate}';
      await _pdfExportGateway.sharePdf(
        bytes: bytes,
        fileName: 'inventory_report_$fileDateSuffix.pdf',
        subject:
            '${ReportType.dailyInventory.arabicTitle} - ${report.periodLabel}',
      );
    }
    return bytes;
  }
}
