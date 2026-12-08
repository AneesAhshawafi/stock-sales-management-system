# توثيق فيتشر المبيعات (`sales`)

> **النطاق:** إدارة فواتير المبيعات والتسعير الفعلي للسطر، والتنسيق الذري العابر للفتشرز (فاتورة + خصم مخزون + قيد وارد بالخزنة + تثبيت مستند اختياري) أو العكس الذري الكامل للفاتورة.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جدولَي `sales` و`sale_lines`، توليد رقم الفاتورة اليومي التسلسلي `INV-YYYYMMDD-0001`، وشاشات قائمة الفواتير وإنشاء الفاتورة وتفاصيل الفاتورة.
- **تنسّق ذرياً مع:**
  - `inventory` (`RecordSaleDeductionUseCase` / `ReverseSaleStockMovementUseCase`)
  - `cashbox` (`RecordSaleCashEntryUseCase` / `ReverseSaleCashEntryUseCase`)
  - `documents` (`CommitPendingDocumentUseCase`)
- **ترفض:** بيع أي منتج `consumable` أو معطل أو بكمية تتجاوز الرصيد المتاح.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `sales_providers.dart`
- **Domain (`lib/features/sales/domain/`):**
  - `entities/`: `sale.dart`, `sale_details.dart`, `sale_filter.dart`, `sale_line.dart`, `sale_line_input.dart`, `sale_status.dart`
  - `repositories/`: `sales_repository.dart`
  - `usecases/`: `create_and_post_sale_usecase.dart`, `get_sales_usecase.dart`, `get_sale_details_usecase.dart`, `reverse_sale_usecase.dart`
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
| `newSale` | `/sales/new` (`sales-new`) | `CreateSaleScreen` | `rootNavigatorKey` |
| `saleDetails` | `/sales/:id` (`sales-details`) | `SaleDetailsScreen(saleId: id)` | `rootNavigatorKey` — استدعاء `SalesRoutes.saleDetailsLocation(id)` |

- زر الرجوع الموحد: `SalesBackButton`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`SaleStatus`:** `draft`, `posted`, `reversed`.
- **`Sale`:** `{int id, String? invoiceNumber, DateTime occurredAt, int createdByUserId, SaleStatus status, Money total, DateTime createdAt, List<SaleLine> lines}`.
- **`SaleLineInput`:** `{int productId, ScaledQuantity quantity, Money unitPrice}` — يحسب `lineTotal = unitPrice.multiplyByScaledQuantity(quantity)`.
- **`SaleLine`:** `{id, saleId, productId, quantity, unitPrice, lineTotal, productName?, unitName?}` (يحفظ لقطة السعر التاريخية دون التأثر بتعديل سعر المنتج لاحقاً).
- **`SaleDetails`:** `{Sale sale, List<SaleLine> lines, String createdByDisplayName, DocumentAttachment? attachment}`.
- **`SaleFilter`:** `{String? searchQuery, DateTime? date, DateTime? fromDate, DateTime? toDate, SaleStatus? status}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | الخطوات الذرية والقواعد | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `CreateAndPostSaleUseCase` | تفتح معاملة `TransactionRunner.runInTransaction(tx)` واحدة ثم: 1) تحسم المستخدم النشط، 2) `insertPostedSale` (ترقيم `INV-YYYYMMDD-0001` وحفظ الفاتورة وبنودها)، 3) `RecordSaleDeductionUseCase`، 4) `RecordSaleCashEntryUseCase` (مع `adoptZeroOpeningIfMissing`)، 5) `CommitPendingDocumentUseCase` عند وجود مرفق. | `EmptyInvoiceFailure`, `InvalidQuantityFailure`, `InvalidPriceFailure`, `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InactiveEntityFailure`, `ZeroOpeningConfirmationRequiredFailure(cashbox)` |
| `ReverseSaleUseCase` | تفتح معاملة واحدة ثم: 1) `markSaleReversed`، 2) `ReverseSaleStockMovementUseCase`، 3) `ReverseSaleCashEntryUseCase`. | `AlreadyReversedFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `GetSalesUseCase` | قائمة الفواتير حسب `SaleFilter` مرتبة من الأحدث. | — |
| `GetSaleDetailsUseCase` | يجلب الفاتورة مع البنود واسم المستخدم والمرفق. | `NotFoundFailure` |

### 4.3 واجهة المستودع (`SalesRepository`)
`resolveActiveUserId({tx})`, `insertPostedSale({required occurredAt, required createdByUserId, required lines, required tx})`, `markSaleReversed({required saleId, required tx})`, `getSales({filter, limit = 50, offset = 0, tx})`, `getSaleDetails(saleId, {tx})`.

---

## 5. قاعدة البيانات (`SQLite`)
- **`sales`:** `(id, invoice_number [UNIQUE], occurred_at, created_by, status, total_minor, created_at)` + فهرس `idx_sales_occurred_status`.
- **`sale_lines`:** `(id, sale_id -> sales, product_id -> products, quantity > 0, unit_price_minor > 0, line_total_minor >= 0)`.
- **Triggers:**
  - `trg_sale_lines_saleable_only_insert` / `trg_sale_lines_saleable_only_update`: تمنع بيع منتجات `consumable` حتى على مستوى SQLite.
- **الربط عبر `sale_id` الفريد:** كل فاتورة منشورة تقابلها صف واحد فريد في `stock_movements (idx_stock_movements_sale_id)` وصف واحد فريد في `cash_transactions (idx_cash_transactions_sale_id)` ومرفق واحد اختياري في `documents (idx_documents_sale_id)`.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/sales_providers.dart`:** `salesDaoProvider`, `salesRepositoryProvider`, `getSalesUseCaseProvider`, `getSaleDetailsUseCaseProvider`, `createAndPostSaleUseCaseProvider`, `reverseSaleUseCaseProvider`.
- **في `presentation/providers/sales_providers.dart`:**
  - `salesListFilterProvider`
  - `salesListProvider` ← يراقب `salesVersionProvider` و`salesListFilterProvider`
  - `saleDetailsProvider.family(saleId)` ← يراقب `salesVersionProvider`
  - `saleableActiveProductsProvider` ← يراقب `catalogVersionProvider` ويجلب `ProductFilter(productType: ProductType.saleable, isActive: true)`
  - `invalidateSalesProviders(ref, {saleId})` ← يرفع `salesVersionProvider` و`inventoryVersionProvider` و`cashboxVersionProvider` معاً!

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **تأكيد الافتتاحي الصفري للخزنة عند أول بيع:** إذا لم يكن للخزنة رصيد افتتاحي بعد، فإن `CreateAndPostSaleUseCase` قد يرمي `ZeroOpeningConfirmationRequiredFailure(target: OpeningBalanceTarget.cashbox)`؛ لذا يجب على واجهة البيع معالجة التأكيد وإعادة الإرسال بـ `adoptZeroOpeningIfMissing: true`.
- **عكس الفاتورة والرصيد النقدي:** عكس الفاتورة يطرح قيمتها من الخزنة، فإذا لم يكفِ رصيد الخزنة الحالي يتم التراجع عن المعاملة كاملة (`InsufficientCashFailure`).
- **تحديد البضاعة القابلة للبيع فقط:** شاشة إنشاء الفاتورة تراقب `saleableActiveProductsProvider`؛ لا تعرض منتجات `consumable` أبداً.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/sales/sales_usecases_test.dart`
- **Integration (SQLite):** `test/integration/features/sales/sales_repository_integration_test.dart`
- **Widget:** `test/widget/features/sales/sales_screens_test.dart`
