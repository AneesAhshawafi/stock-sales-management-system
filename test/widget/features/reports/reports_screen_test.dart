import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/reports_providers.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/stock_movement_type.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_financial_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_inventory_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/pdf_export_gateway.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/reports_repository.dart';
import 'package:stock_sales_management_system/features/reports/presentation/screens/reports_screen.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

class _FakeReportsRepo implements ReportsRepository {
  @override
  Future<DailyFinancialReport> getDailyFinancialReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    return DailyFinancialReport(
      date: localDate,
      currency: 'YER',
      openingDayBalance: const Money(10000),
      entries: <DailyFinancialEntry>[
        DailyFinancialEntry(
          id: 1,
          occurredAt: DateTime(2026, 12, 4, 10, 0),
          transactionType: CashTransactionType.sale,
          direction: CashDirection.inDirection,
          status: CashTransactionStatus.posted,
          description: 'مبيعات (INV-20261204-0001)',
          amount: const Money(5000),
          balanceBefore: const Money(10000),
          balanceAfter: const Money(15000),
          operatorName: 'أحمد',
          invoiceNumber: 'INV-20261204-0001',
          saleId: 1,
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
          attachmentRelativePath: 'documents/2026/12/receipt.jpg',
        ),
      ],
      closingBalance: const Money(15000),
    );
  }

  @override
  Future<DailyInventoryReport> getDailyInventoryReport(
    String localDate, {
    TransactionContext? tx,
  }) async {
    return DailyInventoryReport(
      date: localDate,
      entries: <DailyInventoryEntry>[
        DailyInventoryEntry(
          productId: 1,
          productName: 'سكر',
          unitName: 'كيس',
          movementType: StockMovementType.sale,
          direction: MovementDirection.outDirection,
          quantity: ScaledQuantity.fromInt(2),
          description: 'مبيعات (أحمد)',
          sourceLabel: 'مبيعات',
          operatorName: 'أحمد',
        ),
      ],
    );
  }
}

class _FakePdfGateway implements PdfExportGateway {
  int shareCalls = 0;

  @override
  Future<Uint8List> generateFinancialReportPdf(
    DailyFinancialReport report,
  ) async => Uint8List.fromList('%PDF-1.4\n'.codeUnits);

  @override
  Future<Uint8List> generateInventoryReportPdf(
    DailyInventoryReport report,
  ) async => Uint8List.fromList('%PDF-1.4\n'.codeUnits);

  @override
  Future<void> sharePdf({
    required Uint8List bytes,
    required String fileName,
    String? subject,
  }) async {
    shareCalls++;
  }
}

void main() {
  testWidgets(
    'ReportsScreen switches between financial and inventory reports and exports PDF',
    (tester) async {
      final fakeRepo = _FakeReportsRepo();
      final fakeGateway = _FakePdfGateway();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(
              _FixedClock(DateTime(2026, 12, 4, 14, 0)),
            ),
            reportsRepositoryProvider.overrideWith((ref) async => fakeRepo),
            pdfExportGatewayProvider.overrideWith((ref) async => fakeGateway),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const <Locale>[Locale('ar')],
            localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light,
            home: const ReportsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Default financial report preview.
      expect(find.text('التقرير المالي اليومي'), findsWidgets);
      expect(find.text('2026-12-04'), findsOneWidget);
      expect(find.text('15,000 ر.ي'), findsWidgets);
      expect(find.text('مستند مرفق'), findsOneWidget);

      // Export PDF.
      await tester.tap(find.text('تصدير / مشاركة PDF'));
      await tester.pumpAndSettle();
      expect(fakeGateway.shareCalls, 1);

      // Switch to Inventory report.
      await tester.tap(find.text('تقرير حركة المخزون اليومي'));
      await tester.pumpAndSettle();

      expect(find.text('مبيعات (أحمد)'), findsOneWidget);
      expect(find.text('سكر'), findsOneWidget);
    },
  );
}
