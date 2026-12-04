import 'dart:typed_data';

import '../entities/daily_financial_report.dart';
import '../entities/daily_inventory_report.dart';

/// Pure-Dart gateway contract for rendering and sharing/saving report PDFs.
///
/// Implemented in the data layer using `package:pdf`, `printing`, and
/// `share_plus`, and easily faked in unit/widget tests.
abstract interface class PdfExportGateway {
  /// Generates print-ready RTL Arabic PDF bytes for [report].
  Future<Uint8List> generateFinancialReportPdf(DailyFinancialReport report);

  /// Generates print-ready RTL Arabic PDF bytes for [report].
  Future<Uint8List> generateInventoryReportPdf(DailyInventoryReport report);

  /// Shares or saves the generated PDF [bytes] under [fileName].
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  });
}
