import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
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
import 'package:stock_sales_management_system/features/reports/domain/entities/report_product_balance.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_product_type_filter.dart';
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
  String? lastFinancialToDate;
  String? lastInventoryDate;
  String? lastInventoryToDate;
  int? lastWarehouseId;
  int? lastStatsWarehouseId;
  Set<int> lastProductIds = const <int>{};
  ReportProductTypeFilter lastProductTypeFilter = ReportProductTypeFilter.all;

  @override
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    int? statsWarehouseId,
    TransactionContext? tx,
  }) async {
    lastFinancialDate = localDate;
    lastFinancialToDate = toLocalDate;
    lastWarehouseId = warehouseId;
    lastProductIds = productIds;
    lastProductTypeFilter = productTypeFilter;
    lastStatsWarehouseId = statsWarehouseId;
    return financialReport;
  }

  @override
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    TransactionContext? tx,
  }) async {
    lastInventoryDate = localDate;
    lastInventoryToDate = toLocalDate;
    lastWarehouseId = warehouseId;
    lastProductIds = productIds;
    lastProductTypeFilter = productTypeFilter;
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

  test(
    'Report use cases reject inverted date ranges and forward filters cleanly',
    () async {
      final repo = _FakeReportsRepository(
        financialReport: sampleFinancialReport,
        inventoryReport: sampleInventoryReport,
      );
      final getFinancial = GetDailyFinancialReportUseCase(repo);
      final getInventory = GetDailyInventoryReportUseCase(repo);

      await expectLater(
        () =>
            getFinancial(DateTime(2026, 12, 10), toDate: DateTime(2026, 12, 4)),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        () =>
            getInventory(DateTime(2026, 12, 10), toDate: DateTime(2026, 12, 4)),
        throwsA(isA<ValidationFailure>()),
      );

      await getFinancial(
        DateTime(2026, 12, 1),
        toDate: DateTime(2026, 12, 5),
        productIds: const <int>{1, 2},
        statsWarehouseId: 3,
      );
      expect(repo.lastFinancialDate, '2026-12-01');
      expect(repo.lastFinancialToDate, '2026-12-05');
      expect(repo.lastProductIds, const <int>{1, 2});
      expect(repo.lastStatsWarehouseId, 3);
    },
  );

  test('PdfReportGenerator renders date range, ending stock balances, multiple attachments, and skips corrupt bytes safely', () async {
    final validJpeg = _makeSyntheticJpeg();
    final corruptBytes = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
    final generator = PdfReportGenerator(
      fontLoader: _loadFontFromDisk,
      attachmentLoader: (path) async =>
          path.contains('corrupt') ? corruptBytes : validJpeg,
    );

    final rangedReport = DailyFinancialReport(
      date: '2026-12-01',
      toDate: '2026-12-05',
      currency: 'YER',
      openingDayBalance: const Money(10000),
      closingBalance: const Money(15000),
      warehouseName: 'فرع عدن',
      filteredProductIds: const <int>{1},
      endingProductBalances: <ReportProductBalance>[
        ReportProductBalance(
          productId: 1,
          productName: 'سكر',
          unitName: 'كيس',
          remainingBalance: ScaledQuantity.fromInt(4),
          warehouseId: 2,
          warehouseName: 'فرع عدن',
        ),
      ],
      entries: <DailyFinancialEntry>[
        DailyFinancialEntry(
          id: 1,
          occurredAt: DateTime(2026, 12, 4, 10, 0),
          transactionType: CashTransactionType.sale,
          direction: CashDirection.inDirection,
          status: CashTransactionStatus.posted,
          description: 'مبيعات INV-001',
          amount: const Money(5000),
          balanceBefore: const Money(10000),
          balanceAfter: const Money(15000),
          operatorName: 'أحمد',
          attachmentRelativePaths: const <String>[
            'documents/2026/12/valid_1.jpg',
            'documents/2026/12/corrupt.jpg',
            'documents/2026/12/valid_2.jpg',
          ],
        ),
      ],
    );

    final bytes = await generator.generateFinancialReportPdf(rangedReport);
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('PdfReportGenerator paginates tall, wide, and multi-page attachment sets across both financial and inventory PDFs without TooManyPagesException', () async {
    final tallPng = Uint8List.fromList(
      img.encodePng(img.Image(width: 300, height: 3600)),
    );
    final widePng = Uint8List.fromList(
      img.encodePng(img.Image(width: 3600, height: 300)),
    );
    final normalJpeg = _makeSyntheticJpeg();
    final corruptBytes = Uint8List.fromList(<int>[0, 1, 2, 3, 4]);

    final generator = PdfReportGenerator(
      fontLoader: _loadFontFromDisk,
      attachmentLoader: (path) async {
        if (path.contains('tall')) return tallPng;
        if (path.contains('wide')) return widePng;
        if (path.contains('corrupt')) return corruptBytes;
        return normalJpeg;
      },
    );

    final attachmentPaths = <String>[
      'documents/2026/12/tall_1.png',
      'documents/2026/12/wide_1.png',
      'documents/2026/12/corrupt.jpg',
      'documents/2026/12/normal_1.jpg',
      'documents/2026/12/normal_2.jpg',
      'documents/2026/12/normal_3.jpg',
      'documents/2026/12/normal_4.jpg',
    ];

    final finReport = DailyFinancialReport(
      date: '2026-12-22',
      currency: 'YER',
      openingDayBalance: const Money(10000),
      closingBalance: const Money(25000),
      entries: <DailyFinancialEntry>[
        DailyFinancialEntry(
          id: 1,
          occurredAt: DateTime(2026, 12, 22, 9, 0),
          transactionType: CashTransactionType.sale,
          direction: CashDirection.inDirection,
          status: CashTransactionStatus.posted,
          description: 'دجاج وسط (5 حبة بسعر 3,000 ر.ي)',
          amount: const Money(15000),
          balanceBefore: const Money(10000),
          balanceAfter: const Money(25000),
          operatorName: 'أحمد',
          attachmentRelativePaths: attachmentPaths,
        ),
      ],
    );

    final invReport = DailyInventoryReport(
      date: '2026-12-22',
      warehouseName: 'المخزن الرئيسي',
      entries: <DailyInventoryEntry>[
        DailyInventoryEntry(
          movementId: 1,
          occurredAt: DateTime(2026, 12, 22, 9, 0),
          productId: 1,
          productName: 'دجاج',
          unitName: 'حبة',
          movementType: StockMovementType.receipt,
          direction: MovementDirection.inDirection,
          quantity: ScaledQuantity.fromInt(20),
          description: 'توريد',
          sourceLabel: 'توريد',
          operatorName: 'أحمد',
          attachmentRelativePaths: attachmentPaths,
        ),
      ],
    );

    final finBytes = await generator.generateFinancialReportPdf(finReport);
    final invBytes = await generator.generateInventoryReportPdf(invReport);

    expect(String.fromCharCodes(finBytes.take(5)), '%PDF-');
    expect(String.fromCharCodes(invBytes.take(5)), '%PDF-');
    expect(finBytes.length, greaterThan(1000));
    expect(invBytes.length, greaterThan(1000));
  });

  test('PdfReportGenerator.createPatchedCairoFont maps isolated Arabic Yeh (U+FEF1) for ر.ي in Regular and Bold fonts', () async {
    for (final asset in const <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]) {
      final data = await _loadFontFromDisk(asset);
      final doc = PdfDocument();
      final patched = PdfReportGenerator.createPatchedCairoFont(data)
          .buildFont(doc);
      expect(patched.isRuneSupported(0x064A), isTrue);
      expect(patched.isRuneSupported(0xFEF1), isTrue);
    }
  });
}
