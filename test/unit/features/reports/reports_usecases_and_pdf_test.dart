import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/reports/data/services/pdf_report_generator.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_financial_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_inventory_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_type.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/pdf_export_gateway.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/reports_repository.dart';
import 'package:stock_sales_management_system/features/reports/domain/usecases/export_report_pdf_usecase.dart';
import 'package:stock_sales_management_system/features/reports/domain/usecases/get_daily_financial_report_usecase.dart';
import 'package:stock_sales_management_system/features/reports/domain/usecases/get_daily_inventory_report_usecase.dart';

class _FakeReportsRepository implements ReportsRepository {
  _FakeReportsRepository({
    required this.financialReport,
    required this.inventoryReport,
  });

  final DailyFinancialReport financialReport;
  final DailyInventoryReport inventoryReport;
  String? lastFinancialDate;
  String? lastInventoryDate;

  @override
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    lastFinancialDate = localDate;
    return financialReport;
  }

  @override
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    lastInventoryDate = localDate;
    return inventoryReport;
  }
}

class _FakePdfExportGateway implements PdfExportGateway {
  _FakePdfExportGateway(this.generator);

  final PdfReportGenerator generator;
  Uint8List? sharedBytes;
  String? sharedFileName;
  String? sharedSubject;
  int shareCallCount = 0;

  @override
  Future<Uint8List> generateFinancialReportPdf(DailyFinancialReport report) {
    return generator.generateFinancialReportPdf(report);
  }

  @override
  Future<Uint8List> generateInventoryReportPdf(DailyInventoryReport report) {
    return generator.generateInventoryReportPdf(report);
  }

  @override
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    shareCallCount++;
    sharedBytes = bytes;
    sharedFileName = fileName;
    sharedSubject = subject;
  }
}

Uint8List _makeSyntheticJpeg() {
  final image = img.Image(width: 40, height: 30, numChannels: 3);
  for (final pixel in image) {
    pixel
      ..r = 37
      ..g = 99
      ..b = 235;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

Future<ByteData> _loadFontFromDisk(String assetPath) async {
  final bytes = await File(assetPath).readAsBytes();
  return ByteData.sublistView(bytes);
}

void main() {
  final sampleFinancialReport = DailyFinancialReport(
    date: '2026-12-04',
    currency: 'YER',
    openingDayBalance: const Money(10000),
    entries: <DailyFinancialEntry>[
      DailyFinancialEntry(
        id: 1,
        occurredAt: DateTime(2026, 12, 4, 9, 15),
        transactionType: CashTransactionType.sale,
        direction: CashDirection.inDirection,
        status: CashTransactionStatus.posted,
        description: 'مبيعات (INV-20261204-0001)',
        amount: const Money(5000),
        balanceBefore: const Money(10000),
        balanceAfter: const Money(15000),
        operatorName: 'أحمد',
        invoiceNumber: 'INV-20261204-0001',
        saleId: 10,
        saleLines: <ReportSaleLine>[
          ReportSaleLine(
            productId: 1,
            productName: 'سكر',
            unitName: 'كيس',
            quantity: ScaledQuantity.fromInt(2),
            unitPrice: const Money(2500),
            lineTotal: const Money(5000),
          ),
        ],
      ),
      DailyFinancialEntry(
        id: 2,
        occurredAt: DateTime(2026, 12, 4, 11, 0),
        transactionType: CashTransactionType.bankDeposit,
        direction: CashDirection.outDirection,
        status: CashTransactionStatus.posted,
        description: 'إيداع بنكي',
        amount: const Money(2500),
        balanceBefore: const Money(15000),
        balanceAfter: const Money(12500),
        operatorName: 'أحمد',
        attachmentRelativePath: 'documents/2026/12/deposit.jpg',
      ),
    ],
    closingBalance: const Money(12500),
  );

  final sampleInventoryReport = DailyInventoryReport(
    date: '2026-12-04',
    entries: <DailyInventoryEntry>[
      DailyInventoryEntry(
        movementId: 1,
        occurredAt: DateTime(2026, 12, 4, 8, 30),
        productId: 1,
        productName: 'سكر',
        unitName: 'كيس',
        movementType: StockMovementType.receipt,
        direction: MovementDirection.inDirection,
        quantity: ScaledQuantity.fromInt(10),
        description: 'توريد صباحي',
        sourceLabel: 'توريد',
        operatorName: 'أحمد',
        attachmentRelativePath: 'documents/2026/12/receipt.jpg',
      ),
      DailyInventoryEntry(
        productId: 1,
        productName: 'سكر',
        unitName: 'كيس',
        movementType: StockMovementType.sale,
        direction: MovementDirection.outDirection,
        quantity: ScaledQuantity.fromInt(3),
        description: 'مبيعات (أحمد)',
        sourceLabel: 'مبيعات',
        operatorName: 'أحمد',
      ),
    ],
  );

  test('GetDailyFinancialReportUseCase & GetDailyInventoryReportUseCase format date', () async {
    final repo = _FakeReportsRepository(
      financialReport: sampleFinancialReport,
      inventoryReport: sampleInventoryReport,
    );
    final getFinancial = GetDailyFinancialReportUseCase(repo);
    final getInventory = GetDailyInventoryReportUseCase(repo);

    final fin = await getFinancial(DateTime(2026, 12, 4, 18, 45));
    final inv = await getInventory(DateTime(2026, 12, 4, 18, 45));

    expect(repo.lastFinancialDate, '2026-12-04');
    expect(repo.lastInventoryDate, '2026-12-04');
    expect(fin.closingBalance, const Money(12500));
    expect(inv.entries.length, 2);
  });

  test('PdfReportGenerator produces valid %PDF- bytes with Arabic Cairo fonts & embedded image', () async {
    final jpegBytes = _makeSyntheticJpeg();
    final generator = PdfReportGenerator(
      fontLoader: _loadFontFromDisk,
      attachmentLoader: (_) async => jpegBytes,
    );

    final finBytes = await generator.generateFinancialReportPdf(
      sampleFinancialReport,
    );
    final invBytes = await generator.generateInventoryReportPdf(
      sampleInventoryReport,
    );

    expect(finBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(finBytes.take(5)), '%PDF-');

    expect(invBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(invBytes.take(5)), '%PDF-');
  });

  test(
    'ExportReportPdfUseCase delegates PDF generation and sharing to gateway',
    () async {
      final jpegBytes = _makeSyntheticJpeg();
      final generator = PdfReportGenerator(
        fontLoader: _loadFontFromDisk,
        attachmentLoader: (_) async => jpegBytes,
      );
      final gateway = _FakePdfExportGateway(generator);
      final repo = _FakeReportsRepository(
        financialReport: sampleFinancialReport,
        inventoryReport: sampleInventoryReport,
      );
      final useCase = ExportReportPdfUseCase(
        repository: repo,
        pdfExportGateway: gateway,
      );

      final bytes = await useCase(
        date: DateTime(2026, 12, 4),
        type: ReportType.dailyFinancial,
      );

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(gateway.shareCallCount, 1);
      expect(gateway.sharedFileName, 'financial_report_2026-12-04.pdf');
      expect(gateway.sharedBytes, bytes);
    },
  );
}
