import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/repositories/pdf_export_gateway.dart';
import 'pdf_report_generator.dart';

/// [PdfExportGateway] backed by [PdfReportGenerator] and `share_plus`.
class SharePlusPdfExportGateway implements PdfExportGateway {
  const SharePlusPdfExportGateway(this._generator);

  final PdfReportGenerator _generator;

  @override
  Future<Uint8List> generateFinancialReportPdf(DailyFinancialReport report) {
    return _generator.generateFinancialReportPdf(report);
  }

  @override
  Future<Uint8List> generateInventoryReportPdf(DailyInventoryReport report) {
    return _generator.generateInventoryReportPdf(report);
  }

  @override
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    final file = XFile.fromData(
      bytes,
      mimeType: 'application/pdf',
      name: fileName,
    );
    await SharePlus.instance.share(
      ShareParams(files: <XFile>[file], subject: subject),
    );
  }
}
