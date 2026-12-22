# توثيق فيتشر التقارير وتصدير PDF (`reports`)

> **النطاق:** استخراج التقرير المالي وتقرير حركة المخزون ليوم واحد أو لفترة محددة (`fromDate`–`toDate`) مرتبةً الأحدث أولاً، التصفية حسب المنتجات الرئيسية والمخزن، عرض **إحصائيات الباقي من كل منتج رئيسي حتى `toDate`** في أعلى التقرير، معاينة PDF مستقرة عند تغيير التواريخ، وتوليد ومشاركة ملفات PDF عربية أوفلاين بخط `Cairo` وملحق صور المستندات المتعددة.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** شاشة التقارير `ReportsScreen`، شاشة المعاينة الداخلية `ReportPdfPreviewScreen`، استعلامات التجميع الزمنية والرصيد الختامي التاريخي `ReportsDao`، ومولّد PDF `PdfReportGenerator` وبوابة المشاركة `SharePlusPdfExportGateway`.
- **لا تعدّل البيانات:** قراءة فقط (Read-only) من `cash_transactions`, `stock_movements`, `stock_movement_lines`, `warehouses`, `sales`, `sale_lines`, `products`, `units`, `users`, `documents`.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `reports_providers.dart`
- **Domain (`lib/features/reports/domain/`):**
  - `entities/`: `daily_financial_report.dart` (`ReportSaleLine`, `DailyFinancialEntry`, `DailyFinancialReport`), `daily_inventory_report.dart` (`DailyInventoryEntry`, `DailyInventoryReport`), `report_product_balance.dart` (`ReportProductBalance`), `report_product_type_filter.dart` (`ReportProductTypeFilter`), `report_type.dart`
  - `repositories/`: `reports_repository.dart`, `pdf_export_gateway.dart`
  - `usecases/`: `get_daily_financial_report_usecase.dart`, `get_daily_inventory_report_usecase.dart`, `export_report_pdf_usecase.dart`
- **Data (`lib/features/reports/data/`):**
  - `datasources/`: `reports_dao.dart`
  - `repositories/`: `reports_repository_impl.dart`
  - `services/`: `pdf_report_generator.dart`, `share_plus_pdf_export_gateway.dart`
- **Presentation (`lib/features/reports/presentation/`):**
  - `providers/`: `reports_controller.dart` (`reportFilterProvider` + `reportsControllerProvider` + `reportsWarehousesProvider` + `reportsFilterProductsProvider`)
  - `screens/`: `reports_screen.dart`, `report_pdf_preview_screen.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
- **`AppRoutes.reports` (`/reports`):** يفتح `ReportsScreen` في التبويب الخامس بالشريط السفلي.
- **`ReportPdfPreviewScreen`:** شاشة معاينة PDF داخل التطبيق: تُرسم صفحات الـ PDF مرة واحدة عبر `Printing.raster` (قابلة للحقن عبر `pageRasterizer` في الاختبارات) وتُعرض في `InteractiveViewer(constrained: false)` واحد لضمان السحب لأعلى الملف وأسفله عند التكبير (`0.75x`–`4.0x` مع أزرار `pdf_zoom_out_button`, `pdf_zoom_reset_button`, `pdf_zoom_in_button`)؛ تُدفع عبر `Navigator.push` وتغطى بـ `AsyncOperationOverlay` عند المشاركة.
- **مرفقات كبيرة الحجم أو طويلة/عريضة وترقيم الصفحات:** `PdfReportGenerator._normalizeAttachmentForPdf` يفحص **جميع** المرفقات داخل `Isolate.run` (دون استثناء الأحجام الصغيرة): يفك الترميز، يصحّح اتجاه EXIF (`img.bakeOrientation`)، يقيّد أطول ضلع بـ `1200px` مع الحفاظ على نسبة العرض إلى الارتفاع، ويعيد الترميز كـ baseline JPEG بجودة `78` (ويتخطى الملفات التالفة بأمان بإرجاع `null`). كما يستخدم `pw.MultiPage` خاصية `pageTheme` (`maxPages: 100`, `textDirection: pw.TextDirection.rtl`) مع إرجاع قائمة Widgets مسطّحة مباشرةً (وإرجاع `List<pw.Widget>` من `_buildEndingStockBalancesSection` و`_buildAttachmentsAppendix`) لتفادي `TooManyPagesException` عند امتداد التقرير أو المرفقات لأكثر من صفحة.
- **افتراضي مخزن تقرير المخزون:** ما دام `useDefaultInventoryWarehouse == true` يستخدم تقرير المخزون `Warehouse.defaultWarehouseId` (المخزن الرئيسي) بدل «جميع المخازن» حتى يختار المستخدم نطاقاً صريحاً.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات
- **`ReportType`:** `dailyFinancial` (`'التقرير المالي اليومي'`), `dailyInventory` (`'تقرير حركة المخزون اليومي'`).
- **`ReportProductTypeFilter`:** `all` (`'الكل'` — يشمل جميع الأصناف الرئيسية القابلة للبيع والاستهلاكية)، `saleableOnly` (`'كل المنتجات القابلة للبيع'`)، `consumableOnly` (`'كل المنتجات الاستهلاكية'`).
- **`ReportProductBalance`:** `{int productId, String productName, String unitName, ScaledQuantity remainingBalance, int? warehouseId, String? warehouseName}` (الرصيد المتبقي حتى نهاية `effectiveEndDate`).
- **`DailyFinancialReport`:** `{date, toDate?, currency, openingDayBalance, entries, closingBalance, warehouseName?, filteredProductIds, endingProductBalances}` + `periodLabel`, `effectiveEndDate`, `isSingleDay`, `isProductFiltered`, `totalIncoming`, `totalOutgoing`.
  - كل `DailyFinancialEntry`: `{id, occurredAt, transactionType, direction, status, description, amount, balanceBefore, balanceAfter, operatorName, invoiceNumber?, saleId?, saleLines, attachmentRelativePath?, attachmentRelativePaths}` مع `effectiveAttachmentPaths`. تُحسب الأرصدة التراكمية بترتيب تصاعدي زمنياً ثم تُرجَع `entries` مرتبةً **الأحدث أولاً**. وعند تصفية التقرير بمنتجات رئيسية تطابق سطور المبيعات كلاً من المنتج الرئيسي وجميع أصنافه الفرعية عبر `COALESCE(p.parent_product_id, p.id)`. وعند `transactionType == CashTransactionType.sale` وتوفر `saleLines` يُصاغ `description` مجمّعاً حسب (المنتج، سعر الوحدة) مثل `"دجاج وسط (50 حبة بسعر 5,000 ر.ي)، دجاج وسط (60 حبة بسعر 4,000 ر.ي)"` مع جمع الكميات لنفس السعر.
- **`DailyInventoryReport`:** `{date, toDate?, warehouseName?, filteredProductIds, endingProductBalances, entries}` + `periodLabel`, `effectiveEndDate`.
  - كل `DailyInventoryEntry`: يدعم التحويلات بين المخازن باتجاهها الفعلي للمخزن المحدد (`in` عند كونه وجهة، و`out` عند كونه مصدراً) وجميع المرفقات `effectiveAttachmentPaths`؛ وعند `movementType == StockMovementType.transfer` يُذيّل `description` تلقائياً بـ `" • مع <operatorName>"`. وتُرتّب `entries` **الأحدث أولاً** (`occurredAt DESC, movementId DESC`).
  - **ملاحظة التجميع:** حركات غير المبيعات (`opening`, `receipt`, `issue`, `transfer`, `correction`) تبقى أسطراً فردية بـ `movementId`، أما حركات `'sale'` فتُجمع لكل `(productId, createdByUserId)`.

### 4.2 حالات الاستخدام والعقود
- `GetDailyFinancialReportUseCase(date, {toDate, warehouseId, productIds = const {}, statsWarehouseId, tx})` — يرفض `toDate < date` بـ `ValidationFailure('invalid_date_range')`.
- `GetDailyInventoryReportUseCase(date, {toDate, warehouseId, productIds = const {}, tx})` — يرفض `toDate < date` بـ `ValidationFailure('invalid_date_range')`.
- `ExportReportPdfUseCase`:
  - `call({required date, toDate, warehouseId, productIds = const {}, statsWarehouseId, required type, bool share = true})`.
  - أسماء الملفات المصدّرة: `financial_report_<date>.pdf` (أو `<from>_to_<to>`) و`inventory_report_<date>.pdf` (أو `<from>_to_<to>`).
- **`PdfExportGateway`:** `generateFinancialReportPdf`, `generateInventoryReportPdf`, `sharePdf({required bytes, required fileName, subject})`.

---

## 5. تصميم وتنسيق PDF (`PdfReportGenerator`)

> [!IMPORTANT]
> **قاعدة حرجة في `package:pdf` (`pw.Table`):** حتى داخل `pw.Directionality(textDirection: pw.TextDirection.rtl)`، يضع `pw.Table` العنصر `children[0]` على **اليسار** وآخر عنصر على **اليمين**. لذلك تُرتّب أعمدة الجداول معكوسة برمجياً لتظهر للمستخدم القارئ بالاتجاه الصحيح من اليمين إلى اليسار!

- **الخطوط والألوان:** يحمل `assets/fonts/Cairo-Regular.ttf` و`Cairo-Bold.ttf` أوفلاين من الأصول (`rootBundle.load`) عبر `_CairoArabicTtfFont` الذي يربط رمز الياء المعزولة `U+FEF1` (الناتج عن مشكّل `package:pdf` في `ر.ي` و`شاي`) بغليف `U+064A` الأصلي في خط `Cairo` لمنع ظهور مربعات أو رموز مشوّهة في العملة، ويعرض المبالغ بعملة `ر.ي` عبر `Money.format()`.
- **أعمدة التقرير المالي (`_buildFinancialTable` — ظاهرة من اليمين لليسار):**
  1. `المبلغ` (مع `+`/`-` والعملة `ر.ي`)
  2. `النوع` (إذا كان `sale` يظهر بصيغة `مبيعات (${entry.operatorName})`)
  3. `الوصف`
  *(وعند تصفية التقرير بمنتجات معينة يُعرض ملخص مبيعات تلك المنتجات بدلاً من أرصدة الخزنة الكلية).*
- **أعمدة تقرير المخزون (`_buildInventoryTable` — ظاهرة من اليمين لليسار):**
  1. `رقم الحركة` (`#id` أو `'مجمع'`)
  2. `المنتج`
  3. `الكمية` (`+`/`-`)
  4. `الوحدة`
  5. `الاتجاه` (`وارد`/`صادر`)
  6. `الوصف`
- **تحسين تجربة الفلاتر في `ReportsScreen`:** بطاقة الإعدادات مقسّمة إلى 4 خطوات (نوع التقرير، الفترة الزمنية مع اختصارات `اليوم`/`أمس`/`آخر 7 أيام`/`هذا الشهر` وإظهار التاريخ الفعلي دائماً، المخزن عبر `ChoiceChip`s عندما `<= 4` مخازن وقائمة منسدلة بمفتاح `ValueKey` متغيّر عند `> 4` مخازن، ونطاق المنتجات بـ 3 شرائح سريعة `الكل` / `كل المنتجات القابلة للبيع` / `كل المنتجات الاستهلاكية` بالإضافة إلى زر تحديد منتجات رئيسية معينة)، وسطر تأكيد نطاق التصدير فوق أزرار PDF، وشريط `_ActiveReportScopeBanner` ثابت فوق النتائج مع زر `إعادة ضبط`.
- **قسم إحصائيات الباقي (`_buildEndingStockBalancesSection` في PDF و`_EndingStockBalancesCard` في التطبيق):** يظهر في **أعلى التقرير** (مباشرة بعد بطاقة الملخص وقبل قائمة/جدول الحركات) ويعرض بطاقات ملوّنة واضحة (`أحمر` عند النفاد `<= 0`، `كهرماني` للرصيد المنخفض `<= 5`، `زمردي/تركوازي` للمتوفر `> 5`) محسوبة زمنياً حتى نهاية `toDate`. عند اختيار «الكل» (`ReportProductTypeFilter.all` مع `productIds.isEmpty`) تُعرض أرصدة **جميع الأصناف الرئيسية النشطة (القابلة للبيع والاستهلاكية معاً)** في المخزن المحدد حتى لو لم تتحرك خلال الفترة؛ وعند اختيار `saleableOnly` أو `consumableOnly` تُقيّد البطاقات (وكذلك حركات تقرير المخزون) بذلك النوع، مع استبعاد الأصناف الفرعية من قائمة الفلترة `reportsFilterProductsProvider` ومن بطاقات الباقي.
- **ملحق المستندات (`_buildAttachmentsAppendix`):** يحمّل كافة صور `effectiveAttachmentPaths` لعمليات الفترة مع حماية فك ترميز الصور (`_tryDecodeImage`) لتجنب تعطل PDF بسبب أي ملف تالف.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/reports_providers.dart`:** `reportsDaoProvider`, `reportsRepositoryProvider`, `pdfReportGeneratorProvider`, `pdfExportGatewayProvider`, وProviders للـ 3 UseCases.
- **في `presentation/providers/reports_controller.dart`:**
  - `reportFilterProvider` (`NotifierProvider<ReportFilterNotifier, ReportsFilterState>`): يحفظ نطاق التاريخ `fromDate`/`toDate`، نوع التقرير، المخزن، والمنتجات المختارة بشكل مستقل فلا يضيع التاريخ عند تحديث البيانات أو العودة من المعاينة.
  - `reportsControllerProvider` (`AsyncNotifierProvider<ReportsController, ReportsViewState>`): يراقب `inventoryVersionProvider`, `cashboxVersionProvider`, `salesVersionProvider`, `settingsVersionProvider`, `warehousesVersionProvider`, `catalogVersionProvider`, و`reportFilterProvider` (بالإضافة إلى `selectedInventoryWarehouseIdProvider` كافتراضي لإحصائية الباقي ما لم يبدّله المستخدم).
  - `reportsWarehousesProvider`, `reportsFilterProductsProvider`.
  - دوال التحكم: `setDate`, `setFromDate`, `setToDate`, `setDateRange`, `setReportType`, `setWarehouseId`, `setProductIds`, `setProductTypeFilter`, `clearProductIds`, `resetFilters`, `refreshReport`, `buildPreviewPdfBytes` (`share: false`), `exportPdf` (`share: true`).

---

## 7. الاختبارات المرتبطة (Tests)
- **Unit & PDF:** `test/unit/features/reports/reports_usecases_and_pdf_test.dart`
- **Integration (SQLite):** `test/integration/features/reports/reports_sqlite_integration_test.dart`
- **Widget:** `test/widget/features/reports/reports_screen_test.dart`
