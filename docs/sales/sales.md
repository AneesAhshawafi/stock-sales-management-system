# توثيق فيتشر المبيعات (`sales`)

> **النطاق:** إدارة فواتير المبيعات المرتبطة بمخزن المبيعات المحدد في الإعدادات (`sales_warehouse_id`)، إظهار الإتاحة المخزنية في القائمة وعلى كل بند، استخدام تاريخ العمل المركزي أو تاريخ فاتورة مخصص، إرفاق صور متعددة، والتنسيق الذري العابر للفتشرز للإنشاء والتعديل المباشر والعكس الكامل.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جدولَي `sales` و`sale_lines` (مع `warehouse_id`)، توليد رقم الفاتورة اليومي التسلسلي `INV-YYYYMMDD-0001`، وشاشات قائمة الفواتير (مع شريط المتوفر للمخزن المرتبط) وإنشاء/تعديل الفاتورة وتفاصيل الفاتورة.
- **تنسّق ذرياً مع:**
  - `inventory` (`RecordSaleDeductionUseCase` / `UpdateSaleStockMovementUseCase` / `ReverseSaleStockMovementUseCase`)
  - `cashbox` (`RecordSaleCashEntryUseCase` / `UpdateSaleCashEntryUseCase` / `ReverseSaleCashEntryUseCase`)
  - `documents` (`CommitPendingDocumentUseCase` و`DocumentsRepository`)
  - `settings` (`app_settings.sales_warehouse_id`)
- **ترفض:** بيع أي منتج `consumable` أو معطل أو بكمية تتجاوز الرصيد المتاح في مخزن البيع.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `sales_providers.dart`
- **Domain (`lib/features/sales/domain/`):**
  - `entities/`: `sale.dart`, `sale_details.dart`, `sale_filter.dart`, `sale_line.dart`, `sale_line_input.dart`, `sale_status.dart`
  - `repositories/`: `sales_repository.dart`
  - `usecases/`: `create_and_post_sale_usecase.dart`, `update_sale_usecase.dart`, `get_sales_usecase.dart`, `get_sale_details_usecase.dart`, `reverse_sale_usecase.dart`
- **Data (`lib/features/sales/data/`):**
  - `datasources/`: `sales_dao.dart`
  - `repositories/`: `sales_repository_impl.dart`
- **Presentation (`lib/features/sales/presentation/`):**
  - `sales_routes.dart`
  - `providers/`: `sales_providers.dart`
  - `screens/`: `sales_list_screen.dart`, `create_sale_screen.dart`, `sale_details_screen.dart`
  - `widgets/`: `sales_back_button.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)

| الثابت (`SalesRoutes`) | المسار / الاسم | الشاشة | الموقع |
| --- | --- | --- | --- |
| `sales` (`AppRoutes.sales`) | `/sales` (`sales`) | `SalesListScreen` | التبويب الثاني في الشريط السفلي |
| `newSale` | `/sales/new` (`sales-new`) | `CreateSaleScreen` | `rootNavigatorKey` (يدعم `?editId=` للتعديل المباشر) |
| `saleDetails` | `/sales/:id` (`sales-details`) | `SaleDetailsScreen(saleId: id)` | `rootNavigatorKey` — استدعاء `SalesRoutes.saleDetailsLocation(id)` و`SalesRoutes.saleEditLocation(id)` |

- زر الرجوع الموحد: `SalesBackButton`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`SaleStatus`:** `draft`, `posted`, `reversed`.
- **`Sale`:** `{int id, String? invoiceNumber, int warehouseId, String? warehouseName, DateTime occurredAt, int createdByUserId, SaleStatus status, Money total, DateTime createdAt, List<SaleLine> lines}` مع `canBeEdited` (`isPosted`).
- **`SaleLineInput`:** `{int productId, ScaledQuantity quantity, Money unitPrice}` — يحسب `lineTotal = unitPrice.multiplyByScaledQuantity(quantity)`.
- **`SaleLine`:** `{id, saleId, productId, quantity, unitPrice, lineTotal, productName?, unitName?}` (يحفظ لقطة السعر التاريخية دون التأثر بتعديل سعر المنتج لاحقاً).
- **`SaleDetails`:** `{Sale sale, List<SaleLine> lines, String createdByDisplayName, String warehouseName, DocumentAttachment? attachment, List<DocumentAttachment> attachments}` مع `effectiveAttachments`.
- **`SaleFilter`:** `{String? searchQuery, DateTime? date, DateTime? fromDate, DateTime? toDate, SaleStatus? status, int? warehouseId}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | الخطوات الذرية والقواعد | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `CreateAndPostSaleUseCase` | تفتح معاملة `TransactionRunner.runInTransaction(tx)` واحدة ثم: 1) تحسم المستخدم النشط و`warehouseId` (أو `sales_warehouse_id` افتراضياً)، 2) `insertPostedSale` (ترقيم `INV-YYYYMMDD-0001` وحفظ الفاتورة وبنودها)، 3) `RecordSaleDeductionUseCase` من مخزن البيع، 4) `RecordSaleCashEntryUseCase` (مع `adoptZeroOpeningIfMissing`)، 5) تثبيت مرفق أو عدة مرفقات (`documentDrafts`) مع تنظيف الملفات عند الفشل. | `EmptyInvoiceFailure`, `InvalidQuantityFailure`, `InvalidPriceFailure`, `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InactiveEntityFailure`, `ZeroOpeningConfirmationRequiredFailure(cashbox)` |
| `UpdateSaleUseCase` | تعديل مباشر في نفس سجل الفاتورة داخل معاملة واحدة: 1) `updatePostedSale` (تحديث التاريخ والمخزن والبنود)، 2) `UpdateSaleStockMovementUseCase` (فحص أرصدة جميع المنتجات/المخازن المتأثرة)، 3) `UpdateSaleCashEntryUseCase` (إعادة محاكاة الجدول الزمني للخزنة)، 4) `syncSaleDocuments` + تنظيف الملفات المحذوفة بعد الـ Commit. | `EmptyInvoiceFailure`, `InvalidQuantityFailure`, `InvalidPriceFailure`, `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `ReverseSaleUseCase` | تفتح معاملة واحدة ثم: 1) `markSaleReversed`، 2) `ReverseSaleStockMovementUseCase`، 3) `ReverseSaleCashEntryUseCase`. | `AlreadyReversedFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `GetSalesUseCase` | قائمة الفواتير حسب `SaleFilter` مرتبة من الأحدث مع اسم المخزن. | — |
| `GetSaleDetailsUseCase` | يجلب الفاتورة مع البنود واسم المخزن واسم المستخدم وكل المرفقات (`listBySource`). | `NotFoundFailure` |

### 4.3 واجهة المستودع (`SalesRepository`)
`resolveActiveUserId({tx})`, `resolveSalesWarehouseId({tx})`, `insertPostedSale({required occurredAt, required createdByUserId, warehouseId = 1, required lines, required tx})`, `updatePostedSale({required saleId, required occurredAt, warehouseId, required lines, required tx})`, `syncSaleDocuments({required saleId, addedDocuments, removedDocumentIds, required tx})`, `cleanupDocumentFiles(relativePaths)`, `markSaleReversed({required saleId, required tx})`, `getSales({filter, limit = 50, offset = 0, tx})`, `getSaleDetails(saleId, {tx})`.

---

## 5. قاعدة البيانات (`SQLite`)
- **`sales`:** `(id, invoice_number [UNIQUE], warehouse_id -> warehouses [DEFAULT 1], occurred_at, created_by, status, total_minor, created_at)` + فهرس `idx_sales_occurred_status`.
- **`sale_lines`:** `(id, sale_id -> sales, product_id -> products, quantity > 0, unit_price_minor > 0, line_total_minor >= 0)`.
- **Triggers:**
  - `trg_sale_lines_saleable_only_insert` / `trg_sale_lines_saleable_only_update`: تمنع بيع منتجات `consumable` حتى على مستوى SQLite.
- **الربط عبر `sale_id`:** كل فاتورة منشورة تقابلها صف واحد فريد في `stock_movements (idx_stock_movements_sale_id)` وصف واحد فريد في `cash_transactions (idx_cash_transactions_sale_id)` وعدد غير محدود من المرفقات في `documents (idx_documents_sale_id)` غير الفريد منذ `v2`.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/sales_providers.dart`:** `salesDaoProvider`, `salesRepositoryProvider`, `getSalesUseCaseProvider`, `getSaleDetailsUseCaseProvider`, `createAndPostSaleUseCaseProvider`, `updateSaleUseCaseProvider`, `reverseSaleUseCaseProvider`.
- **في `presentation/providers/sales_providers.dart`:**
  - `salesListFilterProvider`
  - `salesLinkedWarehouseProvider` ← يراقب `settingsVersionProvider` و`warehousesVersionProvider` لحسم `sales_warehouse_id`
  - `salesWarehouseStockSummariesByIdProvider.family(warehouseId)` و`salesWarehouseStockSummariesProvider` ← تراقب `catalogVersionProvider`, `inventoryVersionProvider`, `warehousesVersionProvider`, `settingsVersionProvider` (بضائع `saleable` فقط)
  - `salesListProvider` ← يراقب `salesVersionProvider` و`salesListFilterProvider`
  - `saleDetailsProvider.family(saleId)` ← يراقب `salesVersionProvider`
  - `saleableActiveProductsProvider` ← يراقب `catalogVersionProvider` ويجلب `ProductFilter(productType: ProductType.saleable, isActive: true)`
  - `invalidateSalesProviders(ref, {saleId})` ← يرفع `salesVersionProvider` و`inventoryVersionProvider` و`cashboxVersionProvider` ويُبطل مزودات القائمة والمخزن المرتبط والتفاصيل!

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **تأكيد الافتتاحي الصفري للخزنة عند أول بيع:** إذا لم يكن للخزنة رصيد افتتاحي بعد، فإن `CreateAndPostSaleUseCase` قد يرمي `ZeroOpeningConfirmationRequiredFailure(target: OpeningBalanceTarget.cashbox)`؛ لذا يجب على واجهة البيع معالجة التأكيد وإعادة الإرسال بـ `adoptZeroOpeningIfMissing: true`.
- **عكس الفاتورة والرصيد النقدي:** عكس الفاتورة يطرح قيمتها من الخزنة، فإذا لم يكفِ رصيد الخزنة الحالي يتم التراجع عن المعاملة كاملة (`InsufficientCashFailure`).
- **تعديل الفاتورة والمحاكاة الزمنية:** تعديل قيمة فاتورة منشورة بالنقصان أو ترحيل تاريخها إلى الأمام قد يجعل مصروفاً أو إيداعاً لاحقاً سالباً، فيرفضه `UpdateSaleCashEntryUseCase` بـ `InsufficientCashFailure` ويتراجع عن تعديل الفاتورة والمخزون معاً.
- **تحديد البضاعة القابلة للبيع فقط:** شاشة إنشاء الفاتورة وشريط المتوفر في قائمة المبيعات يستثنيان منتجات `consumable` تماماً.
- **حساب المتوفر أثناء التعديل:** في وضع التعديل داخل `CreateSaleScreen`، يُضاف مقدار المنتج المباع أصلاً في نفس الفاتورة إلى الرصيد المتاح الحالي حتى لا يمنع التعديل أو يشوّه المتبقي المعروض للمستخدم.
- **الأصناف الفرعية (`parentProductId`):** يستخدم `CreateSaleScreen` معرّف `product.stockProductId` (`parentProductId ?? id`) لجلب المتوفر من `salesWarehouseStockSummariesByIdProvider` وتجميع الكميات المطلوبة والأصلية في وضع التعديل، ويعرض اسم المنتج الأب في شريط المتوفر.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/sales/sales_usecases_test.dart`
- **Integration (SQLite):** `test/integration/features/sales/sales_repository_integration_test.dart`
- **Widget:** `test/widget/features/sales/sales_screens_test.dart`
