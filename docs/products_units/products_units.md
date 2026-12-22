# توثيق فيتشر المنتجات ووحدات القياس (`products_units`)

> **النطاق:** إدارة دليل البضائع القابلة للبيع والمستلزمات الاستهلاكية ووحدات القياس المعتمدة، مع تطبيع الأسماء ومنع التكرار والتعطيل الآمن بدلاً من الحذف المرجعي.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** كيانات وحالات استخدام ومستودعات وجداول `products` و`units` وشاشات العرض/الإنشاء/التعديل.
- **لا تملك:** أرصدة المخزون أو حركات التوريد/التصريف (في `inventory`)، ولا الفوترة (في `sales`).
- **تُشعِر الآخرين:** ترفع `catalogVersionProvider` عند أي إنشاء أو تعديل أو تفعيل/تعطيل حتى تتحدث قوائم `inventory` و`sales` و`home` فوراً.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `products_units_providers.dart`
- **Domain (`lib/features/products_units/domain/`):**
  - `entities/`: `product.dart`, `product_filter.dart`, `product_type.dart`, `unit_of_measure.dart` (`UnitNameNormalizer`)
  - `repositories/`: `products_repository.dart`, `units_repository.dart`
  - `usecases/`: `create_unit_usecase.dart`, `get_units_usecase.dart`, `toggle_unit_active_usecase.dart`, `save_product_usecase.dart`, `get_products_usecase.dart`, `get_product_by_id_usecase.dart`, `toggle_product_active_usecase.dart`
- **Data (`lib/features/products_units/data/`):**
  - `datasources/`: `products_dao.dart`, `units_dao.dart`
  - `repositories/`: `products_repository_impl.dart`, `units_repository_impl.dart`
- **Presentation (`lib/features/products_units/presentation/`):**
  - `products_units_routes.dart`
  - `providers/`: `products_providers.dart`, `units_providers.dart`
  - `screens/`: `products_list_screen.dart`, `product_form_screen.dart`, `units_screen.dart`
  - `widgets/`: `products_units_back_button.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
جميعها مسجّلة على `rootNavigatorKey` داخل `lib/core/router/app_router.dart` باستخدام `buildRtlTransitionPage`:

| الثابت | المسار / الاسم | الشاشة | الملاحظات |
| --- | --- | --- | --- |
| `AppRoutes.products` / `ProductsUnitsRoutes.products` | `/products` (`product` / `productsName`) | `ProductsListScreen` | بحث + فلترة بالنوع والنشاط + زر عائم للإضافة |
| `ProductsUnitsRoutes.newProduct` | `/products/new` (`product-new`) | `ProductFormScreen()` | إنشاء منتج جديد |
| `ProductsUnitsRoutes.editProductPattern` | `/products/:id/edit` (`product-edit`) | `ProductFormScreen(productId: id)` | استدعاء `ProductsUnitsRoutes.editProduct(id)` |
| `AppRoutes.units` / `ProductsUnitsRoutes.units` | `/units` (`unitsName`) | `UnitsScreen` | إضافة وحدة + تفعيل/تعطيل |

- زر الرجوع الموحد: `ProductsUnitsBackButton`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`ProductType`:**
  - `saleable` (`'saleable'` — `'بضاعة قابلة للبيع'`): تدخل المخزون وتباع في الفواتير.
  - `consumable` (`'consumable'` — `'مستلزم استهلاكي'`): تدخل المخزون والتصريف فقط؛ `sellingPrice` دائماً `null` وممنوع بيعها.
- **`Product`:** `{int id, String name, ProductType productType, int unitId, String? unitName, Money? sellingPrice, ScaledQuantity? lowStockThreshold, bool isActive, DateTime createdAt, DateTime updatedAt, int? parentProductId, String? parentProductName}` مع `isVariant` و`stockProductId` (`parentProductId ?? id`). **(لا يوجد أي حقل سعر شراء أو تكلفة)**.
  - **الأصناف الفرعية (مستوى واحد فقط):** عند ربط منتج بمنتج أب عام قابل للبيع (`parentProductId`)، يرث وحدة القياس من الأب ويُجبر نوعه `saleable` دون `lowStockThreshold`، ولا يملك رصيد مخزون مستقلاً بل يُخصم رصيد الأب بمقدار وحدة واحدة لكل وحدة مباعة أو مصرّفة. يُمنع تحويل منتج لديه أصناف فرعية إلى استهلاكي أو تغيير وحدته أو تحويله لصنف فرعي.
- **`ProductFilter`:** `{String searchQuery = '', ProductType? productType, bool? isActive}` (`true` للنشطة فقط، `null` للكل).
- **`UnitOfMeasure`:** `{int id, String name, bool isActive, DateTime createdAt}`.
- **`UnitNameNormalizer`:**
  - `cleanDisplayName(raw)`: يزيل محارف العرض الصفري `[\u200B-\u200F\uFEFF]`، ويقص الأطراف، ويوحّد المسافات الداخلية.
  - `comparisonKey(raw)`: يضيف إزالة التطويل والتشكيل العربي `[\u0640\u064B-\u065F\u0670]` ثم `toLowerCase()`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | التوقيع / الدور | قواعد التحقق والأخطاء (`AppFailure`) |
| --- | --- | --- |
| `CreateUnitUseCase` | `call(String rawName, {TransactionContext? tx})` | يرفض الفراغ (`ValidationFailure('empty_unit_name')`) ويرفض التكرار وفق `UnitNameNormalizer.comparisonKey` (`DuplicateUnitFailure`). |
| `GetUnitsUseCase` | `call({bool? isActive, TransactionContext? tx})` | يجلب الوحدات حسب حالة النشاط. |
| `ToggleUnitActiveUseCase` | `call({required int unitId, bool? isActive, TransactionContext? tx})` | يعكس أو يثبت `is_active`؛ يرمي `NotFoundFailure` إن لم توجد الوحدة. |
| `SaveProductUseCase` | `call({int? id, required String name, required ProductType productType, required int? unitId, Money? sellingPrice, ScaledQuantity? lowStockThreshold, bool isActive = true, TransactionContext? tx})` | يرفض الاسم الفارغ (`EmptyProductNameFailure`)، تكرار الاسم بـ `comparisonKey` (`DuplicateProductFailure`)، غياب الوحدة (`UnitRequiredFailure`)، وحدة غير موجودة (`NotFoundFailure`)، اختيار وحدة معطلة لمنتج جديد (`InactiveEntityFailure`)، تحويل منتج مباع إلى `consumable` (`ValidationFailure('cannot_change_sold_product_to_consumable')`)، سعر بيع `<= 0` (`InvalidPriceFailure`)، ويجبر `sellingPrice = null` للمستهلك. |
| `GetProductsUseCase` | `call(ProductFilter filter, {TransactionContext? tx})` | يجلب المنتجات المفلترة مع `unitName`. |
| `GetProductByIdUseCase` | `call(int id, {TransactionContext? tx})` | يجلب منتجاً واحداً أو `null`. |
| `ToggleProductActiveUseCase` | `call({required int productId, bool? isActive, TransactionContext? tx})` | يبدّل `isActive`؛ يرمي `NotFoundFailure` إن لم يوجد. |

### 4.3 واجهات المستودعات (`Repositories`)
- **`UnitsRepository`:** `getAll({bool? isActive, tx})`, `getById(id, {tx})`, `create({required name, required createdAt, tx})`, `setActive({required id, required isActive, tx})`, `isUnitReferenced(id, {tx})`, `deleteUnit(id, {tx})`.
- **`ProductsRepository`:** `getProducts(ProductFilter filter, {tx})`, `getById(id, {tx})`, `create(..., parentProductId?, tx)`, `update(..., parentProductId?, tx)`, `setActive({required id, required isActive, required updatedAt, tx})`, `isProductReferenced(id, {tx})`, `hasVariants(id, {tx})`, `hasSaleLines(id, {tx})`, `deleteProduct(id, {tx})`.

---

## 5. قاعدة البيانات (`SQLite`)
- **`units`:** `id, name, is_active, created_at` + فهرس فريد `idx_units_name_unique` على `(lower(trim(name)))`.
- **`products`:** `id, name, product_type, unit_id -> units(id) ON DELETE RESTRICT, selling_price_minor, low_stock_threshold, is_active, created_at, updated_at, parent_product_id -> products(id) ON DELETE RESTRICT (v3)` + فهارس `idx_products_name`, `idx_products_unit_id`, `idx_products_active_type`, `idx_products_parent_product_id`.
- **Trigger مدمج:** `trg_products_prevent_consumable_if_sold` يمنع تحويل منتج مرتبط بـ `sale_lines` إلى `consumable`.
- كلا الحذفين `deleteProduct` و`deleteUnit` يرمي `CannotDeleteReferencedRecordFailure` عند وجود قيود مرتبطة في الدفاتر.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/products_units_providers.dart`:** `unitsDaoProvider`, `productsDaoProvider`, `unitsRepositoryProvider`, `productsRepositoryProvider`, وProviders لكل UseCase من الـ 7.
- **في `presentation/providers/`:**
  - `productFilterProvider` (`NotifierProvider<ProductFilterNotifier, ProductFilter>` — الافتراضي `isActive: true`)
  - `productsListProvider` (يراقب `catalogVersionProvider` و`productFilterProvider`، ويدعم `toggleActive`)
  - `productDetailProvider.family(productId)`
  - `parentCandidateProductsProvider` (المنتجات العامة القابلة للبيع النشطة غير الفرعية فقط لمنتقي المنتج الأب في `ProductFormScreen`)
  - `unitsListProvider` (يراقب `catalogVersionProvider`، ويدعم `createUnit` و`toggleActive`)
  - `activeUnitsProvider`
- **قاعدة مزامنة إلزامية:** عند أي حفظ/تعديل في `ProductFormScreen` أو `ProductsListNotifier` أو `UnitsListNotifier` يجب استدعاء `ref.read(catalogVersionProvider.notifier).bump()`.

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **تفادي تكرار الأسماء العربية:** لا يكفي فحص `==`؛ لأن `SaveProductUseCase` و`CreateUnitUseCase` يستخدمان `UnitNameNormalizer.comparisonKey` الذي يوحد التشكيل والتطويل والمسافات.
- **مزامنة القوائم في الشاشات الأخرى:** عدم نسيان `catalogVersionProvider.notifier.bump()` يؤدي لبقاء المنتج الجديد غائباً من منتقي المنتجات في التوريد والمبيعات والصفحة الرئيسية حتى يعاد فتح التطبيق أو السحب للتحديث.
- **بضاعة vs استهلاكي:** عند تبديل النوع إلى `consumable` في `ProductFormScreen` يُفرّغ حقل سعر البيع ويُحفظ `null`.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/products_units/products_units_usecases_test.dart`
- **Integration (SQLite):** `test/integration/features/products_units/products_units_sqlite_test.dart`
- **Widget:** `test/widget/features/products_units/products_units_screens_test.dart`
