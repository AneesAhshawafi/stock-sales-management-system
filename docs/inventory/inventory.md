# توثيق فيتشر المخزون (`inventory`)

> **النطاق:** احتساب أرصدة المنتجات من الدفتر (وليس من حقل مخزّن)، تسجيل الرصيد الافتتاحي الوحيد، التوريد، التصريف، عكس الحركات اليدوية بتصحيح تعويضي، وتوفير خصم وعكس المبيعات ذرياً عبر معاملات `sales`.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جداول `warehouses` و`stock_movements` و`stock_movement_lines` وحساب `currentBalance` وتنبيهات `isLowStock` وسجل الحركات (`StockLedgerEntry`) وكيانات وعقود المخازن (`Warehouse`, `WarehousesRepository`).
- **لا تملك:** شاشات الفواتير (في `sales`)، ولا حفظ ملفات المستندات على القرص (تفوّض التثبيت الذري إلى `CommitPendingDocumentUseCase` في `documents`).
- **تعتمد على:** `products_units` (جدول `products` و`units`), `settings` (`app_settings.require_receipt_document`, `active_user_id`).

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `inventory_providers.dart`
- **Domain (`lib/features/inventory/domain/`):**
  - `entities/`: `ledger_status.dart`, `movement_direction.dart`, `product_stock_summary.dart`, `sale_stock_deduction_line.dart`, `stock_ledger_entry.dart`, `stock_movement.dart`, `stock_movement_line.dart`, `stock_movement_type.dart`, `warehouse.dart`
  - `repositories/`: `inventory_repository.dart`, `warehouses_repository.dart`
  - `usecases/`: `get_stock_summaries_usecase.dart`, `get_product_balance_usecase.dart`, `has_opening_balance_usecase.dart`, `resolve_active_user_id_usecase.dart`, `post_opening_balance_usecase.dart`, `post_receipt_usecase.dart`, `post_issue_usecase.dart`, `record_sale_deduction_usecase.dart`, `reverse_stock_movement_usecase.dart`, `reverse_sale_stock_movement_usecase.dart`, `get_stock_ledger_usecase.dart`, `is_receipt_document_required_usecase.dart`, `get_warehouses_usecase.dart`, `create_warehouse_usecase.dart`, `rename_warehouse_usecase.dart`
- **Data (`lib/features/inventory/data/`):**
  - `datasources/`: `inventory_dao.dart`, `warehouses_dao.dart`
  - `repositories/`: `inventory_repository_impl.dart`, `warehouses_repository_impl.dart`
- **Presentation (`lib/features/inventory/presentation/`):**
  - `inventory_routes.dart`
  - `providers/`: `inventory_providers.dart`
  - `screens/`: `inventory_screen.dart`, `stock_opening_screen.dart`, `stock_receipt_screen.dart`, `stock_issue_screen.dart`, `stock_ledger_screen.dart`
  - `widgets/`: `inventory_back_button.dart`, `stock_date_picker_field.dart`, `stock_product_picker_field.dart`, `stock_semantic_badges.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)

| الثابت (`InventoryRoutes`) | المسار / الاسم | الشاشة | الموقع |
| --- | --- | --- | --- |
| `stock` (`AppRoutes.stock`) | `/stock` (`stock`) | `InventoryScreen` | التبويب الثالث في الشريط السفلي |
| `stockOpening` | `/stock/opening` (`stock-opening`) | `StockOpeningScreen` | `rootNavigatorKey` |
| `stockReceipt` | `/stock/receipt` (`stock-receipt`) | `StockReceiptScreen` | `rootNavigatorKey` |
| `stockIssue` | `/stock/issue` (`stock-issue`) | `StockIssueScreen` | `rootNavigatorKey` |
| `stockLedger` | `/stock/ledger` (`stock-ledger`) | `StockLedgerScreen` | `rootNavigatorKey` |

- زر الرجوع الموحد: `InventoryBackButton`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`StockMovementType`:** `opening` (`'رصيد افتتاحي'`), `receipt` (`'توريد'`), `issue` (`'تصريف'`), `sale` (`'مبيعات'`), `correction` (`'تصحيح'`).
- **`MovementDirection`:** `in` (افتتاحي/توريد/تصحيح معكوس من خروج) أو `out` (تصريف/بيع/تصحيح معكوس من دخول).
- **`LedgerStatus`:** `draft`, `posted`, `reversed`.
- **`ProductStockSummary`:** `{productId, productName, productType, unitId?, unitName, currentBalance (ScaledQuantity), lowStockThreshold?, hasOpeningBalance, isLowStock, isActive}`.
- **`StockLedgerEntry`:** يحمل تفاصيل الحركة + `createdByDisplayName` + `attachment` + `reversedId` + `reversedByMovementId` + خاصية `canBeReversed` (`status == posted && movementType != correction && movementType != sale && totalQuantity.isPositive`).
- **`SaleStockDeductionLine`:** `{int productId, ScaledQuantity quantity}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | الغرض والقواعد الحاكمة | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `GetStockSummariesUseCase` | ملخص أرصدة المنتجات المشتق (نشطة فقط افتراضياً) مع دعم البحث | — |
| `GetProductBalanceUseCase` | رصيد منتج محدد (`ScaledQuantity`) | — |
| `HasOpeningBalanceUseCase` | هل للمنتج حركة `opening` (`posted` أو `reversed`) | — |
| `ResolveActiveUserIdUseCase` | يرجع `createdByUserId` أو النشط من `app_settings` | — |
| `PostOpeningBalanceUseCase` | يسجّل الرصيد الافتتاحي الوحيد للمنتج (`quantity >= 0`) | `InvalidQuantityFailure`, `DuplicateOpeningBalanceFailure(product)`, `InactiveEntityFailure` |
| `PostReceiptUseCase` | توريد (`quantity > 0`). يفحص `require_receipt_document`؛ وإن لم يوجد افتتاحي ولم يُمرّر `adoptZeroOpeningIfMissing: true` يطلب تأكيد الصفر؛ يثبّت المرفق داخل المعاملة | `InvalidQuantityFailure`, `ValidationFailure`, `ZeroOpeningConfirmationRequiredFailure(product)`, `InactiveEntityFailure` |
| `PostIssueUseCase` | تصريف (`quantity > 0`) للمنتجات القابلة للبيع والاستهلاكية بعد فحص الرصيد المتاح داخل المعاملة | `InvalidQuantityFailure`, `InsufficientStockFailure`, `InactiveEntityFailure` |
| `RecordSaleDeductionUseCase` | مخصص لـ `CreateAndPostSaleUseCase` داخل `tx`؛ يخصم `movement_type = 'sale'` ويرفض المنتجات المعطلة أو الاستهلاكية أو الرصيد غير الكافي | `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InactiveEntityFailure` |
| `ReverseStockMovementUseCase` | يعكس حركة يدوية: يجعل الأصل `'reversed'` ويضيف حركة `'correction'` بالاتجاه المعاكس، ويرفض لو كان العكس سينزل الرصيد تحت الصفر | `AlreadyReversedFailure`, `InsufficientStockFailure`, `NotFoundFailure` |
| `ReverseSaleStockMovementUseCase` | مخصص لـ `ReverseSaleUseCase` داخل `tx` لعكس حركة `'sale'` المرتبطة بـ `saleId` | `AlreadyReversedFailure`, `NotFoundFailure` |
| `GetStockLedgerUseCase` | يستعلم عن دفتر الحركات (بفلتر منتج/نوع/يوم) | — |
| `IsReceiptDocumentRequiredUseCase` | يقرأ `app_settings.require_receipt_document == 'true'` | — |

---

## 5. قاعدة البيانات والمعادلات (`SQLite`)
- **الجداول:** `stock_movements`, `stock_movement_lines`, وربط المرفقات عبر `documents.stock_movement_id`.
- **معادلة الرصيد المشتق (`InventoryDao.queryStockSummaries`):**
  - `SUM(CASE WHEN m.status IN ('posted','reversed') AND m.direction = 'in' THEN l.quantity WHEN m.status IN ('posted','reversed') AND m.direction = 'out' THEN -l.quantity ELSE 0 END)`.
  - يُحتسب كل من `'posted'` و`'reversed'` لأن العكس يُضاف كسطر `'correction'` معاكس فلا يُحذف الأصل.
- **Triggers SQLite:**
  - `trg_stock_movement_lines_zero_qty_*`: منع `quantity = 0` لغير `'opening'`.
  - `trg_stock_movement_lines_single_opening_*` و`trg_stock_movements_single_opening_on_post`: منع تكرار الافتتاحي لكل منتج.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/inventory_providers.dart`:** `inventoryDaoProvider`, `inventoryRepositoryProvider`, وProviders لكل UseCase من الـ 12.
- **في `presentation/providers/inventory_providers.dart`:**
  - `inventorySearchQueryProvider`
  - `stockSummariesProvider` ← يراقب `catalogVersionProvider` و`inventoryVersionProvider`
  - `activeStockProductsProvider` ← يراقب `catalogVersionProvider` و`inventoryVersionProvider` (لمنتقي المنتجات في الافتتاحي/التوريد/التصريف)
  - `isReceiptDocumentRequiredProvider` ← يراقب `settingsVersionProvider`
  - `stockLedgerEntriesProvider.family(StockLedgerFilter)` ← يراقب `inventoryVersionProvider`
  - الدالة المساعدة `invalidateInventoryProviders(WidgetRef ref)` ترفع `inventoryVersionProvider` وتعمل `invalidate` للمزودات المشتقة.

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **اعتماد الرصيد الافتتاحي الصفري (ADR-003):** أول عملية توريد لمنتج بلا رصيد افتتاحي ترمي `ZeroOpeningConfirmationRequiredFailure`، وعلى الواجهة عرض حوار تأكيد ثم إعادة الاستدعاء مع `adoptZeroOpeningIfMissing: true`.
- **منع عكس حركة المبيعات من دفتر المخزون:** `StockLedgerEntry.canBeReversed` تمنع `movementType == sale`؛ عكس المبيعات يتم فقط عبر `ReverseSaleUseCase` لضمان تزامن الفاتورة والمخزون والخزنة.
- **مراقبة `catalogVersionProvider`:** أي منتقي منتجات نشطة (`activeStockProductsProvider`) يراقب `catalogVersionProvider` و`inventoryVersionProvider` معاً لضمان ظهور المنتجات المضافة حديثاً دون إعادة تشغيل.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/inventory/inventory_usecases_test.dart`
- **Integration (SQLite):** `test/integration/features/inventory/inventory_sqlite_test.dart`, `test/integration/features/inventory/warehouses_sqlite_test.dart`
- **Widget:** `test/widget/features/inventory/inventory_screens_test.dart`
