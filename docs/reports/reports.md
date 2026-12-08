# توثيق فيتشر التقارير وتصدير PDF (`reports`)

> **النطاق:** استخراج التقرير المالي اليومي وتقرير حركة المخزون اليومي ليوم محدد، معاينة التقرير كملف PDF داخل التطبيق قبل المشاركة، وتوليد ومشاركة ملفات PDF عربية أوفلاين بخط `Cairo` وملحق صور المستندات.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** شاشة التقارير `ReportsScreen`، شاشة المعاينة الداخلية `ReportPdfPreviewScreen`، استعلامات التجميع اليومي `ReportsDao`، ومولّد PDF `PdfReportGenerator` وبوابة المشاركة `SharePlusPdfExportGateway`.
- **لا تعدّل البيانات:** قراءة فقط (Read-only) من `cash_transactions`, `stock_movements`, `stock_movement_lines`, `sales`, `products`, `units`, `users`, `documents`.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `reports_providers.dart`
- **Domain (`lib/features/reports/domain/`):**
  - `entities/`: `daily_financial_report.dart` (`ReportSaleLine`, `DailyFinancialEntry`, `DailyFinancialReport`), `daily_inventory_report.dart` (`DailyInventoryEntry`, `DailyInventoryReport`), `report_type.dart`
  - `repositories/`: `reports_repository.dart`, `pdf_export_gateway.dart`
  - `usecases/`: `get_daily_financial_report_usecase.dart`, `get_daily_inventory_report_usecase.dart`, `export_report_pdf_usecase.dart`
- **Data (`lib/features/reports/data/`):**
  - `datasources/`: `reports_dao.dart`
  - `repositories/`: `reports_repository_impl.dart`
  - `services/`: `pdf_report_generator.dart`, `share_plus_pdf_export_gateway.dart`
- **Presentation (`lib/features/reports/presentation/`):**
  - `providers/`: `reports_controller.dart`
  - `screens/`: `reports_screen.dart`, `report_pdf_preview_screen.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
- **`AppRoutes.reports` (`/reports`):** يفتح `ReportsScreen` في التبويب الخامس بالشريط السفلي.
- **`ReportPdfPreviewScreen`:** شاشة معاينة PDF داخل التطبيق (`PdfPreview` من `package:printing`) تُدفع عبر `Navigator.push` عندما يضغط المستخدم على زر المعاينة داخل `ReportsScreen`، وتتيح أيضاً الطباعة والمشاركة.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات
- **`ReportType`:** `dailyFinancial` (`'التقرير المالي اليومي'`), `dailyInventory` (`'تقرير حركة المخزون اليومي'`).
- **`DailyFinancialReport`:** `{date ('YYYY-MM-DD'), currency, openingDayBalance, entries (List<DailyFinancialEntry>), closingBalance}` + محسوبان: `totalIncoming` و`totalOutgoing`.
  - كل `DailyFinancialEntry`: `{id, occurredAt, transactionType, direction, status, description, amount, balanceBefore, balanceAfter, operatorName, invoiceNumber?, saleId?, saleLines, attachmentRelativePath?}`.
- **`DailyInventoryReport`:** `{date ('YYYY-MM-DD'), entries (List<DailyInventoryEntry>)}`.
  - كل `DailyInventoryEntry`: `{movementId?, occurredAt?, productId, productName, unitName, movementType, direction, quantity, description, sourceLabel, operatorName, attachmentRelativePath?}`.
  - **ملاحظة التجميع:** حركات غير المبيعات (`opening`, `receipt`, `issue`, `correction`) تبقى أسطراً فردية بـ `movementId`، أما حركات `'sale'` فتُجمع لكل `(productId, createdByUserId)` بوصف `'مبيعات (${userDisplayName})'` ورقم حركة `'مجمع'`.

### 4.2 حالات الاستخدام والعقود
- `GetDailyFinancialReportUseCase(DateTime date)`
- `GetDailyInventoryReportUseCase(DateTime date)`
- `ExportReportPdfUseCase`:
  - `call({required DateTime date, required ReportType type, bool share = true})` (المعاينة تمرّر `share: false`؛ المشاركة تمرّر `share: true`).
  - `exportFinancialReport(report, {share = true})` / `exportInventoryReport(report, {share = true})`.
  - أسماء الملفات المصدّرة: `financial_report_<date>.pdf` و`inventory_report_<date>.pdf`.
- **`PdfExportGateway`:** `generateFinancialReportPdf`, `generateInventoryReportPdf`, `sharePdf({required bytes, required fileName, subject})`.

---

## 5. تصميم وتنسيق PDF (`PdfReportGenerator`)

> [!IMPORTANT]
> **قاعدة حرجة في `package:pdf` (`pw.Table`):** حتى داخل `pw.Directionality(textDirection: pw.TextDirection.rtl)`، يضع `pw.Table` العنصر `children[0]` على **اليسار** وآخر عنصر على **اليمين**. لذلك تُرتّب أعمدة الجداول معكوسة برمجياً لتظهر للمستخدم القارئ بالاتجاه الصحيح من اليمين إلى اليسار!

- **الخطوط والألوان:** يحمل `assets/fonts/Cairo-Regular.ttf` و`Cairo-Bold.ttf` أوفلاين من الأصول (`rootBundle.load`)، ويعرض المبالغ بعملة `ر.ي` عبر `Money.format()`.
- **أعمدة التقرير المالي (`_buildFinancialTable` — ظاهرة من اليمين لليسار):**
  1. `المبلغ` (مع `+`/`-` والعملة `ر.ي`)
  2. `النوع` (إذا كان `sale` يظهر بصيغة `مبيعات (${entry.operatorName})`)
  3. `الوصف`
  *(لا يُعرض قسم منفصل لتفاصيل بنود الفواتير في التقرير المالي).*
- **أعمدة تقرير المخزون (`_buildInventoryTable` — ظاهرة من اليمين لليسار):**
  1. `رقم الحركة` (`#id` أو `'مجمع'`)
  2. `المنتج`
  3. `الكمية` (`+`/`-`)
  4. `الوحدة`
  5. `الاتجاه` (`وارد`/`صادر`)
  6. `الوصف`
- **ملحق المستندات (`_buildAttachmentsAppendix`):** يحمّل صور `documents/YYYY/MM/<uuid>.jpg` المرفقة لعمليات اليوم ويعرضها في ذيل التقرير.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/reports_providers.dart`:** `reportsDaoProvider`, `reportsRepositoryProvider`, `pdfReportGeneratorProvider`, `pdfExportGatewayProvider`, وProviders للـ 3 UseCases.
- **في `presentation/providers/reports_controller.dart`:**
  - `reportsControllerProvider` (`AsyncNotifierProvider<ReportsController, ReportsViewState>`): يراقب `inventoryVersionProvider`, `cashboxVersionProvider`, `salesVersionProvider`, `settingsVersionProvider` كي يتحدث التقرير تلقائياً عند أي عملية في التطبيق.
  - دوال التحكم: `setDate`, `setReportType`, `refreshReport`, `buildPreviewPdfBytes` (`share: false`), `exportPdf` (`share: true`).

---

## 7. الاختبارات المرتبطة (Tests)
- **Unit & PDF:** `test/unit/features/reports/reports_usecases_and_pdf_test.dart`
- **Integration (SQLite):** `test/integration/features/reports/reports_sqlite_integration_test.dart`
- **Widget:** `test/widget/features/reports/reports_screen_test.dart`
