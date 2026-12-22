import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/di/backup_restore_providers.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
import 'package:stock_sales_management_system/core/di/reports_providers.dart';
import 'package:stock_sales_management_system/core/di/sales_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_result.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/repositories/saf_backup_gateway.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/reports/data/services/pdf_report_generator.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_financial_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_inventory_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_type.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/pdf_export_gateway.dart';
import 'package:stock_sales_management_system/features/sales/domain/entities/sale_line_input.dart';

class _TempRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TempRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

class _TempDocumentStagingProvider implements DocumentTempDirectoryProvider {
  const _TempDocumentStagingProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getTempDirectory() async => directory;
}

class _SteppingClock implements Clock {
  _SteppingClock(this._current);

  DateTime _current;

  @override
  DateTime now() {
    final value = _current;
    _current = _current.add(const Duration(minutes: 5));
    return value;
  }
}

class _InMemorySafGateway implements SafBackupGateway {
  Uint8List? savedBytes;
  String? savedFileName;

  @override
  Future<String?> saveBackupBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    savedFileName = fileName;
    savedBytes = Uint8List.fromList(bytes);
    return 'content://saf/backups/$fileName';
  }

  @override
  Future<PickedBackupFile?> pickBackupFileBytes() async {
    final bytes = savedBytes;
    if (bytes == null) return null;
    return PickedBackupFile(
      fileName: savedFileName ?? 'backup.ssmsbackup',
      bytes: bytes,
    );
  }
}

class _CapturingPdfExportGateway implements PdfExportGateway {
  _CapturingPdfExportGateway(this._generator);

  final PdfReportGenerator _generator;
  final List<({String fileName, Uint8List bytes})> sharedPdfs =
      <({String fileName, Uint8List bytes})>[];

  @override
  Future<Uint8List> generateFinancialReportPdf(DailyFinancialReport report) =>
      _generator.generateFinancialReportPdf(report);

  @override
  Future<Uint8List> generateInventoryReportPdf(DailyInventoryReport report) =>
      _generator.generateInventoryReportPdf(report);

  @override
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    sharedPdfs.add((fileName: fileName, bytes: bytes));
  }
}

Uint8List _createSyntheticJpeg({
  required int r,
  required int g,
  required int b,
}) {
  final image = img.Image(width: 48, height: 48);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

Future<void> _deleteDirectoryWithRetry(Directory dir) async {
  if (!dir.existsSync()) return;
  for (var attempt = 0; attempt < 25; attempt++) {
    try {
      dir.deleteSync(recursive: true);
      return;
    } on FileSystemException {
      if (attempt == 24) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory rootDir;
  late Directory stagingTempDir;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('e2e_lifecycle_root_');
    stagingTempDir = Directory.systemTemp.createTempSync('e2e_lifecycle_tmp_');
  });

  tearDown(() async {
    await _deleteDirectoryWithRetry(rootDir);
    await _deleteDirectoryWithRetry(stagingTempDir);
  });

  ProviderContainer buildContainer({
    required _SteppingClock clock,
    required _InMemorySafGateway safGateway,
    _CapturingPdfExportGateway? pdfGateway,
  }) {
    return ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TempRootDirectoryProvider(rootDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        clockProvider.overrideWithValue(clock),
        documentTempDirectoryProvider.overrideWithValue(
          _TempDocumentStagingProvider(stagingTempDir),
        ),
        safBackupGatewayProvider.overrideWithValue(safGateway),
        if (pdfGateway != null)
          pdfExportGatewayProvider.overrideWith((ref) async => pdfGateway),
      ],
    );
  }

  test('full lifecycle E2E: catalog -> stock -> sales -> cashbox -> users -> reports/PDF -> SAF backup & restore', () async {
    final clock = _SteppingClock(DateTime(2026, 12, 4, 9, 0));
    final safGateway = _InMemorySafGateway();
    final container1 = buildContainer(clock: clock, safGateway: safGateway);

    final pdfGenerator = await container1.read(
      pdfReportGeneratorProvider.future,
    );
    final pdfGateway = _CapturingPdfExportGateway(pdfGenerator);
    final container = buildContainer(
      clock: clock,
      safGateway: safGateway,
      pdfGateway: pdfGateway,
    );
    container1.dispose();

    // 1. Units & products
    final createUnit = await container.read(createUnitUseCaseProvider.future);
    final saveProduct = await container.read(saveProductUseCaseProvider.future);
    final bagUnit = await createUnit('كيس');
    final packUnit = await createUnit('علبة');

    final sugar = await saveProduct(
      name: 'سكر أبيض',
      productType: ProductType.saleable,
      unitId: bagUnit.id,
      sellingPrice: const Money(2500),
      lowStockThreshold: ScaledQuantity.fromInt(5),
    );
    final packaging = await saveProduct(
      name: 'أكياس تغليف',
      productType: ProductType.consumable,
      unitId: packUnit.id,
      sellingPrice: const Money(999), // Cleared automatically for consumable.
    );
    expect(packaging.sellingPrice, isNull);

    // 2. Stock opening, receipt with document, zero-opening adoption, oversell guard
    final stageDoc = await container.read(
      stageTemporaryDocumentUseCaseProvider.future,
    );
    final postStockOpening = await container.read(
      postOpeningBalanceUseCaseProvider.future,
    );
    final postReceipt = await container.read(postReceiptUseCaseProvider.future);
    final postIssue = await container.read(postIssueUseCaseProvider.future);
    final getProductBalance = await container.read(
      getProductBalanceUseCaseProvider.future,
    );
    final getSourceDoc = await container.read(
      getSourceDocumentUseCaseProvider.future,
    );
    final readDocBytes = await container.read(
      readDocumentBytesUseCaseProvider.future,
    );

    await postStockOpening(
      productId: sugar.id,
      quantity: ScaledQuantity.fromInt(10),
      occurredAt: DateTime(2026, 12, 4, 9, 10),
      description: 'رصيد افتتاحي للسكر',
    );

    final receiptImageBytes = _createSyntheticJpeg(r: 37, g: 99, b: 235);
    final receiptDraft = await stageDoc(
      bytes: receiptImageBytes,
      documentType: DocumentType.receiptSlip,
      originalFileName: 'receipt_01.jpg',
    );
    final receiptMovement = await postReceipt(
      productId: sugar.id,
      quantity: ScaledQuantity.fromInt(5),
      occurredAt: DateTime(2026, 12, 4, 9, 20),
      description: 'توريد صباحي',
      documentDraft: receiptDraft,
    );

    final receiptDoc = await getSourceDoc(
      sourceType: DocumentSourceType.stockMovement,
      sourceId: receiptMovement.id,
    );
    expect(receiptDoc, isNotNull);
    expect(
      await readDocBytes(receiptDoc!.relativePath),
      equals(receiptImageBytes),
    );

    // Zero-opening adoption on consumable product
    await expectLater(
      () => postReceipt(
        productId: packaging.id,
        quantity: ScaledQuantity.fromInt(4),
        occurredAt: DateTime(2026, 12, 4, 9, 30),
        adoptZeroOpeningIfMissing: false,
      ),
      throwsA(isA<ZeroOpeningConfirmationRequiredFailure>()),
    );

    await postReceipt(
      productId: packaging.id,
      quantity: ScaledQuantity.fromInt(4),
      occurredAt: DateTime(2026, 12, 4, 9, 35),
      adoptZeroOpeningIfMissing: true,
    );

    // Oversell / over-issue guard
    await expectLater(
      () => postIssue(
        productId: packaging.id,
        quantity: ScaledQuantity.fromInt(5),
        occurredAt: DateTime(2026, 12, 4, 9, 40),
      ),
      throwsA(isA<InsufficientStockFailure>()),
    );
    await postIssue(
      productId: packaging.id,
      quantity: ScaledQuantity.fromInt(1),
      occurredAt: DateTime(2026, 12, 4, 9, 45),
      description: 'صرف تغليف',
    );

    expect(
      await getProductBalance(sugar.id),
      equals(ScaledQuantity.fromInt(15)),
    );
    expect(
      await getProductBalance(packaging.id),
      equals(ScaledQuantity.fromInt(3)),
    );

    // 3. Cashbox opening + multi-line sale INV-20261204-0001 (editable unit price)
    final postCashOpening = await container.read(
      postCashOpeningBalanceUseCaseProvider.future,
    );
    final createAndPostSale = await container.read(
      createAndPostSaleUseCaseProvider.future,
    );
    final getCashBalance = await container.read(
      getCurrentCashBalanceUseCaseProvider.future,
    );

    await postCashOpening(
      amount: const Money(10000),
      occurredAt: DateTime(2026, 12, 4, 10, 0),
      description: 'رصيد خزنة افتتاحي',
    );

    final sale1 = await createAndPostSale(
      occurredAt: DateTime(2026, 12, 4, 10, 15),
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: sugar.id,
          quantity: ScaledQuantity.fromInt(3),
          unitPrice: const Money(2700), // Edited from 2500 YER.
        ),
      ],
    );
    expect(sale1.invoiceNumber, 'INV-20261204-0001');
    expect(sale1.total, const Money(8100));
    expect(
      await getProductBalance(sugar.id),
      equals(ScaledQuantity.fromInt(12)),
    );
    expect(await getCashBalance(), const Money(18100));

    // 4. Expense & bank deposit with document image + negative-cash guard
    final postExpense = await container.read(
      postCashExpenseUseCaseProvider.future,
    );
    final postBankDeposit = await container.read(
      postBankDepositUseCaseProvider.future,
    );

    await expectLater(
      () => postExpense(
        amount: const Money(20000),
        description: 'مصروف يتجاوز الرصيد',
        occurredAt: DateTime(2026, 12, 4, 10, 30),
      ),
      throwsA(isA<InsufficientCashFailure>()),
    );

    await postExpense(
      amount: const Money(1100),
      description: 'فاتورة كهرباء',
      occurredAt: DateTime(2026, 12, 4, 10, 35),
    );

    final depositImageBytes = _createSyntheticJpeg(r: 15, g: 118, b: 110);
    final depositDraft = await stageDoc(
      bytes: depositImageBytes,
      documentType: DocumentType.bankDepositSlip,
      originalFileName: 'deposit_01.jpg',
    );
    final depositEntry = await postBankDeposit(
      amount: const Money(5000),
      description: 'إيداع بنكي يومي',
      occurredAt: DateTime(2026, 12, 4, 11, 0),
      documentDraft: depositDraft,
    );
    expect(await getCashBalance(), const Money(12000));

    final depositDoc = await getSourceDoc(
      sourceType: DocumentSourceType.cashTransaction,
      sourceId: depositEntry.id,
    );
    expect(depositDoc, isNotNull);

    // 5. Local user switch in Settings + second sale INV-20261204-0002 + Reports + PDF
    final createUser = await container.read(createUserUseCaseProvider.future);
    final setActiveUser = await container.read(
      setActiveUserUseCaseProvider.future,
    );
    final secondUser = await createUser('أحمد سالم');
    await setActiveUser(secondUser.id);

    final sale2 = await createAndPostSale(
      occurredAt: DateTime(2026, 12, 4, 12, 0),
      lines: <SaleLineInput>[
        SaleLineInput(
          productId: sugar.id,
          quantity: ScaledQuantity.fromInt(2),
          unitPrice: const Money(2500),
        ),
      ],
    );
    expect(sale2.invoiceNumber, 'INV-20261204-0002');
    expect(sale2.createdByUserId, secondUser.id);
    expect(
      await getProductBalance(sugar.id),
      equals(ScaledQuantity.fromInt(10)),
    );
    expect(await getCashBalance(), const Money(17000));

    final getFinancialReport = await container.read(
      getDailyFinancialReportUseCaseProvider.future,
    );
    final getInventoryReport = await container.read(
      getDailyInventoryReportUseCaseProvider.future,
    );
    final exportReportPdf = await container.read(
      exportReportPdfUseCaseProvider.future,
    );

    final reportDate = DateTime(2026, 12, 4);
    final financialReport = await getFinancialReport(reportDate);
    expect(financialReport.openingDayBalance, Money.zero);
    expect(financialReport.closingBalance, const Money(17000));
    expect(financialReport.entries, hasLength(5));
    // Returned newest-first while preserving exact chronological balances.
    expect(financialReport.entries.first.balanceBefore, const Money(12000));
    expect(financialReport.entries.first.balanceAfter, const Money(17000));
    expect(financialReport.entries.last.balanceBefore, Money.zero);
    expect(financialReport.entries.last.balanceAfter, const Money(10000));
    expect(financialReport.entries.where((e) => e.hasAttachment), hasLength(1));

    final inventoryReport = await getInventoryReport(reportDate);
    final userSaleDescriptions = inventoryReport.entries
        .where((e) => e.movementType == StockMovementType.sale)
        .map((e) => e.description)
        .toList();
    expect(
      userSaleDescriptions,
      containsAll(<String>['مبيعات (المستخدم الرئيسي)', 'مبيعات (أحمد سالم)']),
    );

    final financialPdf = await exportReportPdf(
      date: reportDate,
      type: ReportType.dailyFinancial,
    );
    final inventoryPdf = await exportReportPdf(
      date: reportDate,
      type: ReportType.dailyInventory,
    );
    expect(String.fromCharCodes(financialPdf.take(5)), '%PDF-');
    expect(String.fromCharCodes(inventoryPdf.take(5)), '%PDF-');
    expect(financialPdf.length, greaterThan(depositImageBytes.length));
    expect(pdfGateway.sharedPdfs, hasLength(2));

    // 6. Full .ssmsbackup SAF export -> wipe active DB & documents/ -> restore
    final createBackup = await container.read(
      createBackupUseCaseProvider.future,
    );
    final backupResult = await createBackup();
    expect(backupResult, isNotNull);
    expect(backupResult!.documentCount, 2);
    expect(safGateway.savedBytes, isNotNull);

    final firstDb = await container.read(appDatabaseProvider.future);
    await firstDb.close();
    container.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // Wipe active DB and documents/ completely
    final appPaths = AppPaths.fromDirectory(rootDir);
    for (final suffix in <String>['', '-wal', '-shm']) {
      final dbFile = File('${appPaths.databaseFilePath}$suffix');
      if (dbFile.existsSync()) {
        dbFile.deleteSync();
      }
    }
    final docsDir = Directory(appPaths.documentsDirectoryPath);
    if (docsDir.existsSync()) {
      docsDir.deleteSync(recursive: true);
    }

    // Restore inside fresh container
    final restoredContainer = buildContainer(
      clock: _SteppingClock(DateTime(2026, 12, 4, 16, 0)),
      safGateway: safGateway,
    );
    addTearDown(restoredContainer.dispose);

    final inspectBackup = await restoredContainer.read(
      inspectBackupUseCaseProvider.future,
    );
    final restoreBackup = await restoredContainer.read(
      restoreBackupUseCaseProvider.future,
    );

    final inspection = await inspectBackup.pickAndInspect();
    expect(inspection, isNotNull);
    expect(inspection!.summary.documentCount, 2);
    expect(inspection.summary.tableRowCounts['products'], 2);
    expect(inspection.summary.tableRowCounts['sales'], 2);

    await restoreBackup(
      inspection.archiveBytes,
      fileName: safGateway.savedFileName,
    );

    final restoredGetBalance = await restoredContainer.read(
      getProductBalanceUseCaseProvider.future,
    );
    final restoredCashBalance = await restoredContainer.read(
      getCurrentCashBalanceUseCaseProvider.future,
    );
    final restoredGetSales = await restoredContainer.read(
      getSalesUseCaseProvider.future,
    );
    final restoredGetDoc = await restoredContainer.read(
      getSourceDocumentUseCaseProvider.future,
    );
    final restoredReadBytes = await restoredContainer.read(
      readDocumentBytesUseCaseProvider.future,
    );

    expect(
      await restoredGetBalance(sugar.id),
      equals(ScaledQuantity.fromInt(10)),
    );
    expect(
      await restoredGetBalance(packaging.id),
      equals(ScaledQuantity.fromInt(3)),
    );
    expect(await restoredCashBalance(), const Money(17000));

    final restoredSales = await restoredGetSales();
    expect(restoredSales, hasLength(2));
    expect(
      restoredSales.map((s) => s.invoiceNumber),
      containsAll(<String>['INV-20261204-0001', 'INV-20261204-0002']),
    );

    final restoredReceiptDoc = await restoredGetDoc(
      sourceType: DocumentSourceType.stockMovement,
      sourceId: receiptMovement.id,
    );
    final restoredDepositDoc = await restoredGetDoc(
      sourceType: DocumentSourceType.cashTransaction,
      sourceId: depositEntry.id,
    );
    expect(restoredReceiptDoc, isNotNull);
    expect(restoredDepositDoc, isNotNull);
    expect(
      await restoredReadBytes(restoredReceiptDoc!.relativePath),
      equals(receiptImageBytes),
    );
    expect(
      await restoredReadBytes(restoredDepositDoc!.relativePath),
      equals(depositImageBytes),
    );
  });
}
