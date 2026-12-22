# توثيق النواة المشتركة (`lib/core/` و `lib/app/`) — مرجع الذكاء الاصطناعي

> يوثّق هذا الملف البنية المشتركة التي تعتمد عليها جميع الفتشرز العشر، لتجنب قراءة ملفات `lib/core/**` و`lib/app/**` و`tool/check_architecture.dart` في كل مهمة.

---

## 1. نقطة الدخول والهوية والتهيئة (`lib/main.dart` و `lib/app/app.dart`)

- **اسم التطبيق الرسمي:** `مِداد المحاسبي` (مضبوطاً بكسرة تحت الميم في `app.dart` و`AndroidManifest.xml` و`AppDrawer` وشاشات `about`).
- **معرّف الحزمة Android (`applicationId`):** `com.example.stock_sales_management_system` (يجب عدم تغييره دون طلب صريح).
- **اللغة والاتجاه:** عربي صرف إجباري (`locale: Locale('ar')`, `supportedLocales: [Locale('ar')]`, `GlobalMaterialLocalizations.delegates`, مغلّف بـ `Directionality(textDirection: TextDirection.rtl)`).
- **العملة الموحدة في الواجهات والتقارير:** `ر.ي` فقط (`Money.currencySymbolAr = 'ر.ي'`). في قاعدة البيانات يُخزّن المفتاح `'currency' = 'YER'` داخلياً دون إظهار `YER` للمستخدم.
- **بوابة الترحيب لأول تشغيل (`lib/app/app.dart`):**
  - يراقب `_StockSalesAppView` مزود `onboardingCompletedProvider` (إلا عند تمرير `router` مخصص في اختبارات الـ Widget).
  - يعرض `WelcomeOnboardingScreen` **فقط** عندما يكون `onboardingAsync.value == false` (وليس عند `AsyncLoading` أو `AsyncError`؛ وذلك حتى تمر اختبارات الدخان والشاشة التي لا تحقن `appDatabaseProvider`).
- **اعتماديات `pubspec.yaml` الرئيسية:** `flutter_riverpod`, `go_router`, `sqflite` (`sqflite_common_ffi` في الاختبارات), `path_provider`, `path`, `intl`, `lucide_icons_flutter`, `camera` (CameraX داخل التطبيق), `image_picker` (للمعرض), `image`, `file_picker`, `archive`, `crypto`, `pdf`, `printing`, `share_plus`, `url_launcher`.

---

## 2. خريطة الملفات الأساسية (`lib/core/`)

- **الجذر:** `lib/main.dart`, `lib/app/app.dart`
- **الدومين الصرف (`lib/core/domain/`):**
  - `money.dart` — القيمة النقدية الصحيحة `Money`
  - `scaled_quantity.dart` — الكميات العشرية الدقيقة `ScaledQuantity`
  - `app_failure.dart` — الرسائل الموحدة `AppErrorMessages` وشجرة `AppFailure`
  - `clock.dart` — `Clock` و`SystemClock`
  - `iso_date.dart` — تنسيق وتحليل التواريخ المحلية `IsoDate`
  - `local_user.dart` — `LocalUser`
  - `transaction_runner.dart` — `TransactionContext` و`TransactionRunner`
- **البيانات وقاعدة البيانات (`lib/core/data/` و `lib/core/database/`):**
  - `app_paths.dart` — `AppRootDirectoryProvider`, `PathProviderRootDirectoryProvider`, `AppPaths`
  - `database_schema_v1.dart` — `DbTables` (`v1Tables` + `all`), `AppSettingKeys`, `DatabaseSchemaV1`
  - `database_schema_v2.dart` — `DatabaseSchemaV2` (`version = 2`, الترحيل التلقائي `v1 -> v2`, المخزن الرئيسي رقم `1`)
  - `database_schema_v3.dart` — `DatabaseSchemaV3` (`version = 3`, الترحيل التلقائي `v2 -> v3`, دعم الأصناف الفرعية عبر `products.parent_product_id`)
  - `app_database.dart` — `AppDatabase` (الافتراضي `v3` مع `DatabaseSchemaV3.upgrade`), `SqliteTransactionContext`, `SqliteTransactionRunner`
- **حقن الاعتماديات (`lib/core/di/`):**
  - `core_providers.dart` + ملف `<feature>_providers.dart` لكل فتشر.
- **التوجيه والهيكل والسمة (`lib/core/router/` و `lib/core/presentation/`):**
  - `router/app_routes.dart`, `router/app_router.dart`
  - `presentation/providers/`: `working_date_provider.dart` (`centralWorkingDateProvider` للتاريخ المركزي على مستوى الجلسة)
  - `presentation/shell/`: `app_shell_scaffold.dart`, `app_drawer.dart`, `shell_placeholder_screens.dart`
  - `presentation/theme/`: `app_colors.dart`, `app_typography.dart`, `app_spacing.dart`, `app_motion.dart`, `app_theme.dart`
  - `presentation/widgets/`: `widgets.dart` (يصدّر: `app_buttons.dart`, `app_card.dart`, `confirm_action_dialog.dart`, `empty_state_view.dart`, `labeled_input_field.dart`, `motion_state_switcher.dart`, `operation_date_reminder_banner.dart`, `semantic_badge.dart`).

---

## 3. قواعد المعمارية المفروضة آلياً (`tool/check_architecture.dart`)

تُفحص هذه القواعد في `dart run tool/check_architecture.dart` وفي `test/architecture_check_test.dart`:

1. **`domain/` (`features/*/domain/**` و `core/domain/**` وأي ملف `core/**` مستورد انتقالياً من `domain/`):**
   - **Pure Dart فقط**: ممنوع استيراد `dart:io`, `dart:ui`, `dart:html`, `dart:js`, `dart:js_interop`, `dart:ffi`, `dart:mirrors`.
   - ممنوع استيراد `flutter*`, `riverpod*`, `hooks_riverpod*`, `go_router`, `sqflite*`, `sqlite3*`, `drift`, `path_provider`, `image_picker`, `file_picker`, `permission_handler`, `share_plus`, `printing`.
   - ممنوع استيراد `data/`, `presentation/`, `core/di/`, `core/router/`, `main.dart`, `app.dart`.
2. **`presentation/` (`features/*/presentation/**`, `core/presentation/**`, `core/router/**`):**
   - يعتمد فقط على `domain/` (`entities`, `usecases`, failures) وواجهة المستخدم.
   - ممنوع استيراد `data/` (`features/*/data/**`, `core/data/**`, `core/database/**`).
   - ممنوع استيراد `domain/repositories/**` مباشرة (الربط يتم في `lib/core/di/`).
   - ممنوع استيراد `sqflite*`, `sqlite3*`, `drift`, `main.dart`, `app.dart`.
3. **`data/` (`features/*/data/**`, `core/data/**`, `core/database/**`):**
   - ممنوع استيراد `presentation/`, `core/router/`, `main.dart`, `app.dart`, `flutter/material.dart`, `flutter/widgets.dart`, `flutter/cupertino.dart`, `flutter_riverpod`, `riverpod`, `hooks_riverpod`, `go_router`.
4. **`core/` (باستثناء `core/di/` و `core/router/`):**
   - ممنوع استيراد أي ملف من `features/**`.

---

## 4. قيم النواة الصرفة (`lib/core/domain/`)

### 4.1 `Money` (`money.dart`)
- **التمثيل:** `final int minorAmount` حيث **`1 minor = 1 YER`** (لا توجد هللات/كسور؛ أعداد صحيحة `int64` فقط، صفر `double`).
- **الثوابت:** `Money.currencyCode = 'YER'`, `Money.currencySymbolAr = 'ر.ي'`, `Money.zero = Money(0)`.
- **التحليل (`parse` / `tryParse`):** يقبل الأرقام الإنجليزية والعربية (`٠-٩`) والفارسية (`۰-۹`) مع فواصل الآلاف `,` أو `٬` ويرفض الكسور العشرية.
- **العمليات:** `+`, `-`, `-()`، `abs()`, `multiplyByInt(int)`, `multiplyByScaledQuantity(ScaledQuantity)` (باستخدام `BigInt` مع تقريب النصف بعيداً عن الصفر: `(abs + 500) ~/ 1000`).
- **التنسيق:** `formatNumber()` (`12,500`)، `format({includeCurrency = true, currencyLabel = 'ر.ي'})` (`12,500 ر.ي`)، `toDisplayString()`.

### 4.2 `ScaledQuantity` (`scaled_quantity.dart`)
- **التمثيل:** `final int scaledValue` حيث **`actualQuantity * 1000`** (`scale = 1000`, يدعم حتى **3 منازل عشرية** دون `double`).
- **المصانع والثوابت:** `ScaledQuantity.zero` (`0`), `ScaledQuantity.one` (`1000`), `ScaledQuantity.fromInt(int)`, `parseDecimal(String)` / `tryParseDecimal(String)` (يقبل `.` و`٫` والأرقام العربية والهندية، ويرفض أكثر من 3 خانات عشرية).
- **التنسيق:** `toDisplayString({bool trimTrailingZeros = true})` (`3000 -> "3"`, `1250 -> "1.25"`).

### 4.3 `IsoDate` و `Clock` و `LocalUser`
- **`IsoDate`:**
  - `formatDate(DateTime)` → `YYYY-MM-DD` (محلي)
  - `formatCompactDate(DateTime)` → `YYYYMMDD` (لترقيم الفواتير `INV-YYYYMMDD-0001`)
  - `formatTimestamp(DateTime)` → `YYYY-MM-DDTHH:mm:ss.SSS` (23 محرفاً لضمان صحة الترتيب المعجمي والاستعلام اليومي في SQLite)
  - `formatTimeHm(DateTime)` → `HH:mm`
  - `localDayBounds(DateTime)` → `({String startInclusive, String endInclusive})` (`T00:00:00.000` .. `T23:59:59.999`)
- **`Clock`:** واجهة `DateTime now()`؛ التنفيذ الافتراضي `SystemClock`.
- **`LocalUser`:** `{int id, String displayName, bool isActive}`، والافتراضي `defaultPrimaryUserId = 1` باسم `'المستخدم الرئيسي'`.

### 4.4 `AppFailure` و `AppErrorMessages` (`app_failure.dart`)
كل خطأ مجال يرث `sealed class AppFailure implements Exception` ويحمل `message` عربي للمستخدم و`code` برمجي ثابت:

| الفئة (`AppFailure`) | `code` | الرسالة الافتراضية |
| --- | --- | --- |
| `EmptyProductNameFailure` | `empty_product_name` | `أدخل اسم المنتج.` |
| `DuplicateProductFailure` | `duplicate_product` | `يوجد منتج آخر بنفس الاسم.` |
| `UnitRequiredFailure` | `unit_required` | `اختر وحدة القياس.` |
| `DuplicateUnitFailure` | `duplicate_unit` | `وحدة القياس موجودة مسبقاً.` |
| `EmptyWarehouseNameFailure` | `empty_warehouse_name` | `أدخل اسم المخزن.` |
| `DuplicateWarehouseFailure` | `duplicate_warehouse` | `يوجد مخزن آخر بنفس الاسم.` |
| `InvalidQuantityFailure` | `invalid_quantity` | `أدخل كمية أكبر من صفر.` |
| `InvalidAmountFailure` | `invalid_amount` | `أدخل مبلغاً أكبر من صفر.` |
| `InvalidPriceFailure` | `invalid_price` | `أدخل سعر بيع صالحاً أكبر من صفر.` |
| `EmptyInvoiceFailure` | `empty_invoice` | `أضف صنفاً واحداً على الأقل إلى الفاتورة.` |
| `ValidationFailure` | `validation_error` | (مخصصة) |
| `InsufficientStockFailure` | `insufficient_stock` | `الكمية المطلوبة أكبر من الرصيد المتاح.` |
| `InsufficientCashFailure` | `insufficient_cash` | `المبلغ أكبر من رصيد الخزنة.` *(يحمل أيضاً `availableBalance`, `requestedAmount`, `occurredAt`)* |
| `ConsumableNotSaleableFailure` | `consumable_not_saleable` | `لا يمكن بيع هذا المنتج لأنه مصنف كمستلزم استهلاكي.` |
| `InactiveEntityFailure` | `inactive_entity` | `هذا السجل معطل ولا يمكن استخدامه في عمليات جديدة.` |
| `DuplicateOpeningBalanceFailure` | `duplicate_opening_balance` | حسب `OpeningBalanceTarget` (`product` / `cashbox`) |
| `ZeroOpeningConfirmationRequiredFailure` | `zero_opening_confirmation_required` | رسالة تأكيد اعتماد الصفر حسب `OpeningBalanceTarget` |
| `AlreadyReversedFailure` | `already_reversed` | `تم عكس هذه العملية مسبقاً.` |
| `CannotDeleteReferencedRecordFailure` | `cannot_delete_referenced_record` | `لا يمكن حذف سجل مرتبط بعمليات سابقة؛ يمكنك تعطيله بدلاً من ذلك.` |
| `NotFoundFailure` | `not_found` | `السجل المطلوب غير موجود.` |
| `AttachmentLimitExceededFailure` | `attachment_limit_exceeded` | `لا يمكن إرفاق أكثر من مستند واحد لكل عملية.` |
| `DocumentStorageFailure` | `document_storage_failed` | `تعذر حفظ صورة المستند.` |
| `CorruptedBackupFailure` | `corrupted_backup` | رسالة تلف النسخة الاحتياطية |
| `IncompatibleBackupVersionFailure` | `incompatible_backup_version` | رسالة عدم توافق إصدار النسخة |
| `TransactionAbortedFailure` | `transaction_aborted` | `تعذر حفظ العملية. لم يتم تغيير الأرصدة.` |
| `UnexpectedFailure` | `unexpected` | `حدث خطأ غير متوقع.` |

---

## 5. قاعدة البيانات `DatabaseSchemaV1` و `DatabaseSchemaV2` (`database_schema_v1.dart`, `database_schema_v2.dart`, `app_database.dart`)

- **تهيئة `AppDatabase`:** يفعّل `PRAGMA foreign_keys = ON;` في `onOpen` (كي تعمل إعادة بناء الجداول داخل `onUpgrade` بأمان قبل إعادة التحقق بـ `PRAGMA foreign_key_check`), و`PRAGMA journal_mode = WAL;`, `PRAGMA synchronous = NORMAL;`, `PRAGMA busy_timeout = 5000;` في `onConfigure` (مع استثناء WAL للمسارات داخل الذاكرة `inMemoryDatabasePath`).
- **أمان المعاملات المتداخلة (`SqliteTransactionRunner`):** يتتبع المعاملة النشطة عبر `Zone`؛ أي استدعاء `runInTransaction` متداخل يفتح SQLite `SAVEPOINT` بدلاً من استدعاء `db.transaction` المتداخل (لتفادي deadlock في `sqflite`).
- **قاعدة صارمة:** جميع الجداول الـ 11 تستخدم **`INTEGER` و `TEXT` فقط — صفر أعمدة `REAL`**.

### ملخص الجداول الـ 11 (`DbTables` — Schema v2)
1. `units`: `(id, name, is_active, created_at)` + فهرس فريد `idx_units_name_unique` على `lower(trim(name))`.
2. `products`: `(id, name, product_type ['saleable'|'consumable'], unit_id -> units, selling_price_minor, low_stock_threshold, is_active, created_at, updated_at, parent_product_id -> products [v3])` + قيد `product_type != 'consumable' OR selling_price_minor IS NULL` + فهرس `idx_products_parent_product_id`.
3. `users`: `(id, display_name, is_active)`.
4. `warehouses` *(v2)*: `(id, name, is_default, is_active, created_at, updated_at)` + فهرس فريد `idx_warehouses_name_unique`؛ البذرة الأولية `(1, 'المخزن الرئيسي', 1, 1)`.
5. `sales`: `(id, invoice_number [UNIQUE], warehouse_id -> warehouses [DEFAULT 1], occurred_at, created_by -> users, status ['draft'|'posted'|'reversed'], total_minor, created_at)`.
6. `sale_lines`: `(id, sale_id -> sales, product_id -> products, quantity, unit_price_minor, line_total_minor)`.
7. `stock_movements`: `(id, movement_type ['opening'|'receipt'|'issue'|'sale'|'transfer'|'correction'], direction ['in'|'out'], warehouse_id -> warehouses [DEFAULT 1], target_warehouse_id -> warehouses, occurred_at, description, document_number, sale_id -> sales [UNIQUE], reversed_id -> stock_movements [UNIQUE], created_by -> users, status ['draft'|'posted'|'reversed'], created_at)`.
8. `stock_movement_lines`: `(id, movement_id -> stock_movements, product_id -> products, quantity >= 0, line_description)`.
9. `cash_transactions`: `(id, transaction_type ['opening'|'sale'|'expense'|'bank_deposit'|'correction'], direction ['in'|'out'], occurred_at, amount_minor >= 0, description, sale_id -> sales [UNIQUE], reversed_id -> cash_transactions [UNIQUE], balance_before_minor, balance_after_minor, created_by -> users, status ['draft'|'posted'|'reversed'], created_at)` + فهرس جزئي فريد `idx_cash_transactions_single_opening`.
10. `documents`: `(id, stock_movement_id, cash_transaction_id, sale_id, document_type, file_path, original_file_name, created_at)` + قيد XOR (مفتاح أب واحد فقط غير فارغ) + **فهارس غير فريدة** منذ `v2` لإتاحة عدد غير محدود من الصور لكل عملية.
11. `app_settings`: `(key PRIMARY KEY, value)`.

### الـ Triggers المدمجة (11 Trigger)
- منع `quantity = 0` في `stock_movement_lines` لغير `movement_type = 'opening'` (3 Triggers).
- منع وجود أكثر من رصيد افتتاحي واحد (`posted` أو `reversed`) لكل **`(product_id, warehouse_id)`** منذ `v2` (3 Triggers).
- منع `amount_minor <= 0` في `cash_transactions` لغير `transaction_type = 'opening'` (2 Triggers).
- منع بيع أو تعديل نوع منتج مباع إلى `consumable` في `sale_lines` و`products` (3 Triggers).

### البيانات الأولية (`seedStatements` + الترقية v2)
- مستخدم رقم `1`: `'المستخدم الرئيسي'` (`is_active = 1`).
- مخزن افتراضي رقم `1`: `'المخزن الرئيسي'` (`is_default = 1`).
- إعدادات: `currency = 'YER'`, `schema_version = '2'`, `active_user_id = '1'`, `require_receipt_document = 'false'`, `sales_warehouse_id = '1'`, `enable_central_working_date = 'true'`, `enable_operation_date_reminder = 'true'`, `enable_low_stock_alerts = 'true'` *(مفتاح `AppSettingKeys.enableLowStockAlerts` للتحكم المركزي بتنبيهات انخفاض المخزون من الإعدادات)*. (يُضاف `onboarding_completed` لاحقاً عند إتمام شاشة الترحيب، و`last_backup_at` عند النسخ الاحتياطي).

---

## 6. المسارات المحلية (`AppPaths`) ومزودات النواة (`core_providers.dart`)

- **`AppPaths`:**
  - اسم القاعدة الافتراضي: `stock_sales.db` داخل `getApplicationDocumentsDirectory()`.
  - مسار المستندات النسبي في SQLite: `documents/YYYY/MM/<uuid>.jpg`؛ وتتحقق `resolveRelativeDocumentPath` من عدم وجود `..` أو `\` أو مسارات مطلقة أو خروج عن `documents/` (متطلب ADR-005).
- **مزودات النواة (`core_providers.dart`):**
  - `clockProvider`, `appRootDirectoryProvider`, `databaseFactoryProvider`, `appPathsProvider`, `appDatabaseProvider`, `transactionRunnerProvider`.
- **عدّادات التحديث العابرة للفتشرز (`DataVersionNotifier`):**
  - `catalogVersionProvider` (المنتجات والوحدات)
  - `inventoryVersionProvider` (حركات المخزون)
  - `cashboxVersionProvider` (حركات الخزنة)
  - `salesVersionProvider` (فواتير المبيعات)
  - `settingsVersionProvider` (المستخدمون وإعدادات التشغيل)
  - `warehousesVersionProvider` (إنشاء أو إعادة تسمية المخازن)
  - `bumpAllDataVersions(Ref ref)`: يرفع العدادات الستة دفعة واحدة (يُستخدم بعد استعادة نسخة احتياطية).

---

## 7. التوجيه والهيكل المشترك (`AppRoutes`, `AppRouter`, `AppShellScaffold`, `AppDrawer`)

- **تبويبات الشريط السفلي الخمسة (`StatefulShellRoute.indexedStack`):**
  1. `AppRoutes.home` (`/`) ← `HomeScreen` (`الرئيسية`)
  2. `AppRoutes.sales` (`/sales`) ← `SalesListScreen` (`المبيعات`)
  3. `AppRoutes.stock` (`/stock`) ← `InventoryScreen` (`المخزون`)
  4. `AppRoutes.cashbox` (`/cashbox`) ← `CashboxScreen` (`الخزنة`)
  5. `AppRoutes.reports` (`/reports`) ← `ReportsScreen` (`التقارير`)
- **المسارات الثانوية على `rootNavigatorKey` (تستخدم `buildRtlTransitionPage`):**
  - `/more` (`MorePlaceholderScreen`), `/products`, `/products/new`, `/products/:id/edit`, `/units`, `/stock/opening`, `/stock/receipt`, `/stock/issue`, `/stock/transfer`, `/stock/ledger`, `/stock/movements/:id`, `/cashbox/opening`, `/cashbox/expense/new`, `/cashbox/deposit/new`, `/cashbox/transactions/:id`, `/sales/new`, `/sales/:id`, `/settings`, `/backup-restore`, `/about-app`, `/about-developer`.
- **القائمة الجانبية (`AppDrawer`) و`AppShellScaffold.openDrawer(context)`:**
  - `AppDrawer` يعرض شعار `assets/logo/logo.png` وعنوان `مِداد المحاسبي` وروابط: المنتجات، وحدات القياس، الإعدادات، النسخ الاحتياطي والاستعادة، عن التطبيق، عن المطوّر.
  - أي شاشة فرعية تنفّذ `Navigator.of(context).pop()` ثم `context.push(...)`.
- **السمة والمكونات المشتركة:** خط `Cairo` (400/500/700)، ألوان مسطحة بدون ظلال (`elevation: 0`)، حالات التحميل/البيانات عبر `MotionStateSwitcher`، وتغطية الحفظ والتغذية الراجعة غير المتزامنة عبر `AsyncOperationOverlay` و`AppSnackBarFeedback` (`async_feedback.dart`).

---

## 8. اختبارات النواة والمزالق المهمة

- **ملفات الاختبار:**
  - `test/architecture_check_test.dart`, `test/smoke_test.dart`, `test/p1_assets_and_icons_test.dart`, `test/widget/app_shell_test.dart`, `test/widget/core/working_date_widget_test.dart`
  - `test/unit/core/`: `app_failure_test.dart`, `app_paths_test.dart`, `clock_and_iso_date_test.dart`, `local_user_test.dart`, `money_test.dart`, `scaled_quantity_test.dart`
  - `test/integration/core/`: `app_database_schema_v1_test.dart`, `app_database_schema_v2_test.dart`, `app_database_schema_v3_test.dart`, `core_providers_test.dart`, و`test/integration/e2e_full_lifecycle_test.dart`.
- **مزالق للذكاء الاصطناعي:**
  - لا تستخدم `dart format .` على ويندوز إذا كان مجلد `build/` موجوداً بسبب حد `MAX_PATH`؛ استخدم دائماً `dart format lib test tool`.
  - في اختبارات الـ Widget التي تشغّل `StockSalesApp()` دون قاعدة بيانات، `onboardingCompletedProvider` يعطي `AsyncError`، ولذلك `showWelcome` يفحص `== false` تحديداً.
  - في أي اختبار يستعمل `sqflite_common_ffi` داخل `testWidgets`, تجنب تجميد `FakeAsync` واستخدم `tester.runAsync` أو Fakes منضبطة كما في اختبارات السويت الحالية.
