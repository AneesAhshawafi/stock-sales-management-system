import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/products_units_providers.dart';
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
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/inventory/domain/repositories/warehouses_repository.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/get_warehouses_usecase.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_filter.dart';
import 'package:stock_sales_management_system/features/products_units/domain/entities/product_type.dart';
import 'package:stock_sales_management_system/features/products_units/domain/repositories/products_repository.dart';
import 'package:stock_sales_management_system/features/products_units/domain/usecases/get_products_usecase.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_financial_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/daily_inventory_report.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_product_balance.dart';
import 'package:stock_sales_management_system/features/reports/domain/entities/report_product_type_filter.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/pdf_export_gateway.dart';
import 'package:stock_sales_management_system/features/reports/domain/repositories/reports_repository.dart';
import 'package:stock_sales_management_system/features/reports/presentation/providers/reports_controller.dart';
import 'package:stock_sales_management_system/features/reports/presentation/screens/report_pdf_preview_screen.dart';
import 'package:stock_sales_management_system/features/reports/presentation/screens/reports_screen.dart';

final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

class _FakeReportsRepo implements ReportsRepository {
  String? lastFromDate;
  String? lastToDate;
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
    lastFromDate = localDate;
    lastToDate = toLocalDate;
    lastWarehouseId = warehouseId;
    lastProductIds = productIds;
    lastProductTypeFilter = productTypeFilter;
    lastStatsWarehouseId = statsWarehouseId;
    return DailyFinancialReport(
      date: localDate,
      toDate: toLocalDate,
      currency: 'YER',
      openingDayBalance: const Money(10000),
      warehouseName: statsWarehouseId == 2 ? 'فرع عدن' : 'المخزن الرئيسي',
      filteredProductIds: productIds,
      productTypeFilter: productTypeFilter,
      endingProductBalances: <ReportProductBalance>[
        ReportProductBalance(
          productId: 1,
          productName: 'سكر',
          unitName: 'كيس',
          remainingBalance: ScaledQuantity.fromInt(8),
          warehouseId: statsWarehouseId,
          warehouseName: statsWarehouseId == 2 ? 'فرع عدن' : 'المخزن الرئيسي',
        ),
      ],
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
    String? toLocalDate,
    int? warehouseId,
    Set<int> productIds = const <int>{},
    ReportProductTypeFilter productTypeFilter = ReportProductTypeFilter.all,
    TransactionContext? tx,
  }) async {
    lastFromDate = localDate;
    lastToDate = toLocalDate;
    lastWarehouseId = warehouseId;
    lastProductIds = productIds;
    lastProductTypeFilter = productTypeFilter;
    return DailyInventoryReport(
      date: localDate,
      toDate: toLocalDate,
      warehouseName: warehouseId == 2 ? 'فرع عدن' : null,
      filteredProductIds: productIds,
      productTypeFilter: productTypeFilter,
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

class _FakeWarehousesRepository implements WarehousesRepository {
  @override
  Future<List<Warehouse>> getWarehouses({
    bool? isActive,
    TransactionContext? tx,
  }) async => <Warehouse>[
    Warehouse(
      id: 1,
      name: 'المخزن الرئيسي',
      isDefault: true,
      isActive: true,
      createdAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
    Warehouse(
      id: 2,
      name: 'فرع عدن',
      isDefault: false,
      isActive: true,
      createdAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeProductsRepository implements ProductsRepository {
  @override
  Future<List<Product>> getProducts(
    ProductFilter filter, {
    TransactionContext? tx,
  }) async => <Product>[
    Product(
      id: 1,
      name: 'سكر',
      productType: ProductType.saleable,
      unitId: 1,
      unitName: 'كيس',
      sellingPrice: const Money(2500),
      isActive: true,
      createdAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
    Product(
      id: 2,
      name: 'سكر فرعي',
      productType: ProductType.saleable,
      unitId: 1,
      unitName: 'كيس',
      sellingPrice: const Money(2600),
      parentProductId: 1,
      parentProductName: 'سكر',
      isActive: true,
      createdAt: DateTime(2026, 12, 4),
      updatedAt: DateTime(2026, 12, 4),
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
      final listScrollable = find.byType(Scrollable).first;
      expect(find.text('التقرير المالي'), findsWidgets);
      expect(find.text('2026-12-04'), findsWidgets);

      // Export PDF.
      await tester.scrollUntilVisible(
        find.text('تصدير / مشاركة PDF'),
        200,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تصدير / مشاركة PDF'));
      await tester.pumpAndSettle();
      expect(fakeGateway.shareCalls, 1);

      await tester.scrollUntilVisible(
        find.text('15,000 ر.ي'),
        250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('15,000 ر.ي'), findsWidgets);

      await tester.scrollUntilVisible(
        find.text('مستند مرفق'),
        250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('مستند مرفق'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const Key('reports_active_scope_banner')),
        -250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('reports_active_scope_banner')),
        findsOneWidget,
      );

      // Switch to Inventory report.
      await tester.scrollUntilVisible(
        find.text('حركة المخزون'),
        -250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('حركة المخزون').first);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('مبيعات (أحمد)'),
        250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('مبيعات (أحمد)'), findsOneWidget);
      expect(find.text('سكر'), findsOneWidget);
    },
  );

  testWidgets(
    'ReportsScreen preserves selected date range/filters across data version bumps and shows ending stock stats',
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
            getWarehousesUseCaseProvider.overrideWith(
              (ref) async => GetWarehousesUseCase(_FakeWarehousesRepository()),
            ),
            getProductsUseCaseProvider.overrideWith(
              (ref) async => GetProductsUseCase(_FakeProductsRepository()),
            ),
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

      // Ending stock statistics colored cards appear ABOVE the entries list.
      final listScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('reports_ending_stock_stats_card')),
        250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      final endingCardFinder = find.byKey(
        const Key('reports_ending_stock_stats_card'),
      );
      expect(endingCardFinder, findsOneWidget);
      expect(
        find.byKey(const Key('reports_ending_balance_card_1')),
        findsOneWidget,
      );
      expect(find.text('8 كيس'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('مبيعات (INV-20261204-0001)'),
        150,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      if (endingCardFinder.evaluate().isNotEmpty) {
        expect(
          tester.getTopLeft(endingCardFinder).dy,
          lessThan(
            tester.getTopLeft(find.text('مبيعات (INV-20261204-0001)')).dy,
          ),
        );
      }

      // Product filter provider exposes only main products (excludes variants).
      final element = tester.element(find.byType(ReportsScreen));
      final container = ProviderScope.containerOf(element);
      final filterProducts = await container.read(
        reportsFilterProductsProvider.future,
      );
      expect(filterProducts.map((p) => p.name).toList(), <String>['سكر']);

      // Change date range and product filter via controller, then bump versions.
      await container
          .read(reportsControllerProvider.notifier)
          .setDateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 3));
      await container
          .read(reportsControllerProvider.notifier)
          .setWarehouseId(2);
      await container.read(reportsControllerProvider.notifier).setProductIds(
        <int>{1},
      );
      await tester.pumpAndSettle();

      // Bump cashbox/sales version -> selected dates & filters must NOT reset!
      container.read(salesVersionProvider.notifier).bump();
      container.read(cashboxVersionProvider.notifier).bump();
      await tester.pumpAndSettle();

      expect(fakeRepo.lastFromDate, '2026-12-01');
      expect(fakeRepo.lastToDate, '2026-12-03');
      expect(fakeRepo.lastStatsWarehouseId, 2);
      expect(fakeRepo.lastProductIds, <int>{1});
      expect(find.text('2026-12-01'), findsOneWidget);
      expect(find.text('2026-12-03'), findsOneWidget);
      expect(find.text('النطاق المعروض الآن (مفلتر)'), findsOneWidget);

      // Switch product type filter chips (all / saleableOnly / consumableOnly).
      await tester.scrollUntilVisible(
        find.byKey(const Key('reports_product_type_consumable')),
        -250,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(
        find.byKey(const Key('reports_product_type_consumable')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('reports_product_type_consumable')),
      );
      await tester.pumpAndSettle();
      expect(
        fakeRepo.lastProductTypeFilter,
        ReportProductTypeFilter.consumableOnly,
      );
      expect(fakeRepo.lastProductIds, isEmpty);

      await tester.ensureVisible(
        find.byKey(const Key('reports_product_type_saleable')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reports_product_type_saleable')));
      await tester.pumpAndSettle();
      expect(
        fakeRepo.lastProductTypeFilter,
        ReportProductTypeFilter.saleableOnly,
      );

      // Quick reset returns to defaults cleanly.
      await tester.scrollUntilVisible(
        find.byKey(const Key('reports_reset_filters_button')),
        250,
        scrollable: listScrollable,
      );
      await tester.ensureVisible(
        find.byKey(const Key('reports_reset_filters_button')),
      );
      await tester.tap(find.byKey(const Key('reports_reset_filters_button')));
      await tester.pumpAndSettle();
      expect(fakeRepo.lastFromDate, '2026-12-04');
      expect(fakeRepo.lastToDate, isNull);
      expect(fakeRepo.lastProductIds, isEmpty);
      expect(fakeRepo.lastProductTypeFilter, ReportProductTypeFilter.all);
      await tester.scrollUntilVisible(
        find.byKey(const Key('reports_active_scope_banner')),
        -250,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.text('النطاق المعروض الآن'), findsOneWidget);
    },
  );

  testWidgets(
    'ReportPdfPreviewScreen supports InteractiveViewer zoom and toolbar zoom controls',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light,
          home: ReportPdfPreviewScreen(
            title: 'معاينة التقرير',
            pdfBytes: Uint8List.fromList(<int>[0x25, 0x50, 0x44, 0x46]),
            onShare: () async {},
            pageRasterizer: (_) async => <Uint8List>[_tinyPng],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pdf_zoom_in_button')));
      await tester.pump();
      expect(find.text('125%'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pdf_zoom_reset_button')));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pdf_zoom_out_button')));
      await tester.pump();
      expect(find.text('75%'), findsOneWidget);
    },
  );
}
