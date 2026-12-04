import 'dart:typed_data';

import 'package:stock_sales_management_system/core/domain/iso_date.dart';

import '../entities/daily_financial_report.dart';
import '../entities/daily_inventory_report.dart';
import '../entities/report_type.dart';
import '../repositories/pdf_export_gateway.dart';
import '../repositories/reports_repository.dart';

/// Generates PDF bytes for a daily report and optionally triggers sharing.
class ExportReportPdfUseCase {
  const ExportReportPdfUseCase({
    required this._repository,
    required this._pdfExportGateway,
  });

  final ReportsRepository _repository;
  final PdfExportGateway _pdfExportGateway;

  /// Fetches the report for [date] and [type], generates PDF bytes, and shares
  /// if [share] is true.
  Future<Uint8List> call({
    required DateTime date,
    required ReportType type,
    bool share = true,
  }) async {
    final localDate = IsoDate.formatDate(date);
    switch (type) {
      case ReportType.dailyFinancial:
        final report = await _repository.getDailyFinancialReport(localDate);
        return exportFinancialReport(report, share: share);
      case ReportType.dailyInventory:
        final report = await _repository.getDailyInventoryReport(localDate);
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
      await _pdfExportGateway.sharePdf(
        bytes: bytes,
        fileName: 'financial_report_${report.date}.pdf',
        subject: '${ReportType.dailyFinancial.arabicTitle} - ${report.date}',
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
      await _pdfExportGateway.sharePdf(
        bytes: bytes,
        fileName: 'inventory_report_${report.date}.pdf',
        subject: '${ReportType.dailyInventory.arabicTitle} - ${report.date}',
      );
    }
    return bytes;
  }
}
