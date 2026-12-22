# توثيق فيتشر المخزون (`inventory`)

> **النطاق:** احتساب أرصدة المنتجات من الدفتر لكل مخزن أو إجمالاً (وليس من حقل مخزّن)، تسجيل الرصيد الافتتاحي الوحيد لكل `(منتج، مخزن)`، التوريد والتصريف متعددي المنتجات، **التحويل المخزني** بين المخازن (`transfer`)، تفاصيل الحركات والتعديل المباشر ذرياً، عكس الحركات اليدوية، وتوفير خصم وعكس المبيعات ذرياً عبر معاملات `sales`.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جداول `warehouses` و`stock_movements` و`stock_movement_lines` وحساب `currentBalance` وتنبيهات `isLowStock` وسجل الحركات (`StockLedgerEntry`) وكيانات وعقود المخازن (`Warehouse`, `WarehousesRepository`).
- **لا تملك:** شاشات الفواتير (في `sales`)، ولا حفظ ملفات المستندات على القرص (تفوّض التثبيت الذري إلى `CommitPendingDocumentUseCase` في `documents`).
- **تعتمد على:** `products_units` (جدول `products` و`units`), `settings` (`app_settings.require_receipt_document`, `active_user_id`).

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `inventory_providers.dart`
- **Domain (`lib/features/inventory/domain/`):**
  - `entities/`: `ledger_status.dart`, `movement_direction.dart`, `product_stock_summary.dart`, `sale_stock_deduction_line.dart`, `stock_ledger_entry.dart`, `stock_movement.dart`, `stock_movement_line.dart`, `stock_movement_line_input.dart`, `stock_movement_type.dart`, `warehouse.dart`
  - `repositories/`: `inventory_repository.dart`, `warehouses_repository.dart`
  - `usecases/`: `get_stock_summaries_usecase.dart`, `get_product_balance_usecase.dart`, `has_opening_balance_usecase.dart`, `resolve_active_user_id_usecase.dart`, `post_opening_balance_usecase.dart`, `post_receipt_usecase.dart`, `post_issue_usecase.dart`, `post_warehouse_transfer_usecase.dart`, `get_stock_movement_details_usecase.dart`, `update_stock_movement_usecase.dart`, `stock_movement_validation.dart`, `record_sale_deduction_usecase.dart`, `update_sale_stock_movement_usecase.dart`, `reverse_stock_movement_usecase.dart`, `reverse_sale_stock_movement_usecase.dart`, `get_stock_ledger_usecase.dart`, `is_receipt_document_required_usecase.dart`, `get_warehouses_usecase.dart`, `create_warehouse_usecase.dart`, `rename_warehouse_usecase.dart`
- **Data (`lib/features/inventory/data/`):**
  - `datasources/`: `inventory_dao.dart`, `warehouses_dao.dart`
  - `repositories/`: `inventory_repository_impl.dart`, `warehouses_repository_impl.dart`
- **Presentation (`lib/features/inventory/presentation/`):**
  - `inventory_routes.dart`
  - `providers/`: `inventory_providers.dart`
  - `screens/`: `inventory_screen.dart`, `stock_opening_screen.dart`, `stock_receipt_screen.dart`, `stock_issue_screen.dart`, `stock_transfer_screen.dart`, `stock_ledger_screen.dart`, `stock_movement_details_screen.dart`
  - `widgets/`: `inventory_back_button.dart`, `stock_date_picker_field.dart`, `stock_movement_form_helper.dart`, `stock_movement_lines_editor.dart`, `stock_product_picker_field.dart`, `stock_semantic_badges.dart`, `warehouse_picker_field.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)

| الثابت (`InventoryRoutes`) | المسار / الاسم | الشاشة | الموقع |
| --- | --- | --- | --- |
| `stock` (`AppRoutes.stock`) | `/stock` (`stock`) | `InventoryScreen` | التبويب الثالث في الشريط السفلي |
| `stockOpening` | `/stock/opening` (`stock-opening`) | `StockOpeningScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `stockReceipt` | `/stock/receipt` (`stock-receipt`) | `StockReceiptScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `stockIssue` | `/stock/issue` (`stock-issue`) | `StockIssueScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `stockTransfer` | `/stock/transfer` (`stock-transfer`) | `StockTransferScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `stockLedger` | `/stock/ledger` (`stock-ledger`) | `StockLedgerScreen` | `rootNavigatorKey` (يدعم `?warehouseId=`) |
| `stockMovementDetailsPattern` | `/stock/movements/:id` (`stock-movement-details`) | `StockMovementDetailsScreen` | `rootNavigatorKey` |

- زر الرجوع الموحد: `InventoryBackButton`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`StockMovementType`:** `opening` (`'رصيد افتتاحي'`), `receipt` (`'توريد'`), `issue` (`'تصريف'`), `sale` (`'مبيعات'`), `transfer` (`'تحويل مخزني'`), `correction` (`'تصحيح'`).
- **`MovementDirection`:** `in` (افتتاحي/توريد/تصحيح معكوس من خروج) أو `out` (تصريف/بيع/تحويل مخزني من المصدر/تصحيح معكوس من دخول).
- **`LedgerStatus`:** `draft`, `posted`, `reversed`.
- **`ProductStockSummary`:** `{productId, productName, productType, unitId?, unitName, currentBalance (ScaledQuantity), lowStockThreshold?, hasOpeningBalance, isLowStock, isActive}`.
- **`StockLedgerEntry`:** يحمل تفاصيل الحركة + `warehouseId`/`warehouseName` + `targetWarehouseId?`/`targetWarehouseName?` + `createdByDisplayName` + `attachments` (`effectiveAttachments` و`attachment` للتوافق) + `reversedId` + `reversedByMovementId` + `canBeReversed` + `canBeEdited` (`status == posted && movementType != correction && movementType != sale`).
- **`StockMovementLineInput` & `SaleStockDeductionLine`:** `{int productId, ScaledQuantity quantity}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | الغرض والقواعد الحاكمة | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `GetStockSummariesUseCase` | ملخص أرصدة المنتجات المشتق (نشطة فقط افتراضياً) مع دعم البحث | — |
| `GetProductBalanceUseCase` | رصيد منتج محدد (`ScaledQuantity`) | — |
| `HasOpeningBalanceUseCase` | هل للمنتج حركة `opening` (`posted` أو `reversed`) | — |
| `ResolveActiveUserIdUseCase` | يرجع `createdByUserId` أو النشط من `app_settings` | — |
| `PostOpeningBalanceUseCase` | يسجّل الرصيد الافتتاحي الوحيد للمنتج (`quantity >= 0`) | `InvalidQuantityFailure`, `DuplicateOpeningBalanceFailure(product)`, `InactiveEntityFailure` |
| `PostReceiptUseCase` | توريد لمنتج واحد أو عدة منتجات (`lines`، `quantity > 0`) إلى `warehouseId`. يفحص `require_receipt_document`؛ ويطلب تأكيد الصفر عند فقدان الافتتاحي في المخزن؛ ويثبّت مرفقاً أو أكثر ذرياً | `InvalidQuantityFailure`, `ValidationFailure`, `ZeroOpeningConfirmationRequiredFailure(product)`, `InactiveEntityFailure` |
| `PostIssueUseCase` | تصريف لمنتج واحد أو عدة منتجات (`lines`، `quantity > 0`) من `warehouseId` بعد فحص الرصيد المتاح في المخزن ويثبّت المرفقات | `InvalidQuantityFailure`, `InsufficientStockFailure`, `InactiveEntityFailure` |
| `PostWarehouseTransferUseCase` | تحويل مخزني ذري لمنتج أو أكثر من `sourceWarehouseId` إلى `targetWarehouseId` مع رفض نفس المخزن وإنشاء افتتاحي صفري تلقائياً بالوجهة إذا لزم | `ValidationFailure`, `InsufficientStockFailure`, `InactiveEntityFailure` |
| `UpdateStockMovementUseCase` | تعديل مباشر في نفس السجل لأي حركة `posted` غير `sale`/`correction` مع إعادة فحص أرصدة جميع `(productId, warehouseId)` المتأثرة ذرياً وتنظيف الملفات المحذوفة بعد الـ commit | `ValidationFailure`, `InsufficientStockFailure`, `DuplicateOpeningBalanceFailure`, `NotFoundFailure` |
| `GetStockMovementDetailsUseCase` | يجلب تفاصيل الحركة كاملة مع أسماء المخازن والأسطر والمرفقات والربط العكسي | `NotFoundFailure` |
| `RecordSaleDeductionUseCase` | مخصص لـ `CreateAndPostSaleUseCase` داخل `tx`؛ يخصم `movement_type = 'sale'` من `warehouseId` ويرفض المنتجات المعطلة أو الاستهلاكية أو الرصيد غير الكافي | `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InactiveEntityFailure` |
| `UpdateSaleStockMovementUseCase` | مخصص لـ `UpdateSaleUseCase` داخل `tx`؛ يحدّث حركة `'sale'` في نفس السجل ويفحص الأرصدة غير السالبة لكل منتج ومخزن متأثر | `ConsumableNotSaleableFailure`, `InsufficientStockFailure`, `InactiveEntityFailure`, `NotFoundFailure` |
| `ReverseStockMovementUseCase` | يعكس حركة يدوية (بما فيها `transfer` بفحص رصيد الوجهة أولاً): يجعل الأصل `'reversed'` ويضيف حركة `'correction'` بالاتجاه المعاكس | `AlreadyReversedFailure`, `InsufficientStockFailure`, `NotFoundFailure` |
| `ReverseSaleStockMovementUseCase` | مخصص لـ `ReverseSaleUseCase` داخل `tx` لعكس حركة `'sale'` المرتبطة بـ `saleId` | `AlreadyReversedFailure`, `NotFoundFailure` |
| `GetStockLedgerUseCase` | يستعلم عن دفتر الحركات (بفلتر منتج/مخزن/نوع/يوم) | `ValidationFailure` |
| `IsReceiptDocumentRequiredUseCase` | يقرأ `app_settings.require_receipt_document == 'true'` | — |
| `GetWarehousesUseCase` / `CreateWarehouseUseCase` / `RenameWarehouseUseCase` | استعراض وإنشاء وتعديل أسماء المخازن مع منع التكرار | `EmptyWarehouseNameFailure`, `DuplicateWarehouseFailure`, `NotFoundFailure` |

---

## 5. قاعدة البيانات والمعادلات (`SQLite`)
- **الجداول:** `stock_movements`, `stock_movement_lines`, وربط المرفقات عبر `documents.stock_movement_id`.
- **معادلة الرصيد المشتق (`InventoryDao.queryStockSummaries` و`queryProductBalance`):**
  - تستبعد `queryStockSummaries` الأصناف الفرعية (`p.parent_product_id IS NULL`) لأن الرصيد مملوك للمنتج الأب فقط.
  - عند البيع (`recordSaleDeduction` / `updateSaleStockMovement`) أو التصريف (`postIssue` / تعديل `issue`) لصنف فرعي، يُحوَّل السطر تلقائياً إلى المنتج الأب مع حفظ اسم الصنف الفرعي في `line_description`.
  - تُرفض عمليات الرصيد الافتتاحي والتوريد والتحويل المباشرة على الأصناف الفرعية (`code: 'variant_stock_not_allowed'`).
  - عند تمرير `warehouseId`: يحتسب صافي `m.warehouse_id = ?` (`in` موجب، `out` سالب) مضافاً إليه `m.target_warehouse_id = ?` (`transfer` موجب للوجهة، وعكسها `correction` سالب للوجهة).
  - عند الإجمال (`warehouseId == null`): يحتسب الحركات ذات `m.target_warehouse_id IS NULL` فقط لأن التحويل بين المخازن محايد إجمالياً.
  - يُحتسب كل من `'posted'` و`'reversed'` لأن العكس يُضاف كسطر `'correction'` معاكس فلا يُحذف الأصل.
- **Triggers SQLite (`schema v2`):**
  - `trg_stock_movement_lines_zero_qty_*`: منع `quantity = 0` لغير `'opening'`.
  - `trg_stock_movement_lines_single_opening_*` و`trg_stock_movements_single_opening_on_post`: منع تكرار الافتتاحي لكل زوج `(product_id, warehouse_id)`.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/inventory_providers.dart`:** `inventoryDaoProvider`, `inventoryRepositoryProvider`, وProviders لكل UseCase من الـ 13 (بما فيها `updateSaleStockMovementUseCaseProvider`).
- **في `presentation/providers/inventory_providers.dart`:**
  - `inventorySearchQueryProvider`
  - `selectedInventoryWarehouseIdProvider` (افتراضياً `Warehouse.defaultWarehouseId = 1`)
  - `inventoryWarehousesProvider` ← يراقب `warehousesVersionProvider`
  - `stockSummariesProvider` ← يراقب `catalogVersionProvider` و`inventoryVersionProvider` و`warehousesVersionProvider` و`selectedInventoryWarehouseIdProvider`
  - `activeStockProductsProvider` و`warehouseStockProductsProvider.family(warehouseId)` ← تراقب `catalogVersionProvider` و`inventoryVersionProvider` و`warehousesVersionProvider`
  - `isReceiptDocumentRequiredProvider` ← يراقب `settingsVersionProvider`
  - تراقب شاشة `InventoryScreen` مزود `enableLowStockAlertsProvider` لإظهار/إخفاء شارة وبطاقة تنبيهات انخفاض المخزون حسب إعدادات التطبيق فقط.
  - حوارات إنشاء وإعادة تسمية المخازن تُدار عبر `StatefulWidget` مستقل (`_WarehouseNameDialog`) يمتلك `TextEditingController` ويتخلّص منه داخل `State.dispose()` لتفادي خطأ `_dependents.isEmpty` أثناء حركة إغلاق الحوار.
  - `stockLedgerEntriesProvider.family(StockLedgerFilter)` و`stockMovementDetailsProvider.family(movementId)`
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
