# توثيق فيتشر الإعدادات والمستخدمين والترحيب (`settings`)

> **النطاق:** إدارة المستخدمين المحليين (بدون كلمات مرور أو صلاحيات)، إدارة المخازن وتحديد مخزن المبيعات، إعدادات التشغيل العامة في `app_settings` (المستخدم النشط وإلزامية مرفق التوريد والتاريخ المركزي وتنبيه التاريخ)، وشاشة الترحيب لأول تشغيل `WelcomeOnboardingScreen`.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جدولَي `users` و`app_settings` (ما عدا كتابة `last_backup_at` التي تديرها `backup_restore` عند التصدير)، وإعدادات التطبيق، وتدفق الترحيب لأول تشغيل.
- **تعتمد على `inventory`:** تستخدم كيانات وحالات استخدام المخازن (`GetWarehousesUseCase`, `CreateWarehouseUseCase`, `RenameWarehouseUseCase`) وتخزّن اختيار مخزن المبيعات في `app_settings.sales_warehouse_id`.
- **تُشعِر الآخرين:** ترفع `settingsVersionProvider` عند تعديل المستخدمين أو إعدادات التشغيل أو إتمام الترحيب، وترفع `warehousesVersionProvider` عند إنشاء/تعديل اسم مخزن.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `settings_providers.dart`
- **Domain (`lib/features/settings/domain/`):**
  - `entities/`: `app_settings_state.dart`
  - `repositories/`: `settings_repository.dart`
  - `usecases/`: `get_users_usecase.dart`, `create_user_usecase.dart`, `rename_user_usecase.dart`, `set_active_user_usecase.dart`, `toggle_user_active_usecase.dart`, `delete_user_usecase.dart`, `get_app_settings_usecase.dart`, `set_require_receipt_document_usecase.dart`, `complete_onboarding_usecase.dart`, `set_sales_warehouse_usecase.dart`, `set_central_working_date_enabled_usecase.dart`, `set_operation_date_reminder_enabled_usecase.dart`, `set_low_stock_alerts_enabled_usecase.dart`
- **Data (`lib/features/settings/data/`):**
  - `datasources/`: `settings_dao.dart`
  - `repositories/`: `settings_repository_impl.dart`
- **Presentation (`lib/features/settings/presentation/`):**
  - `controllers/`: `settings_controller.dart`
  - `screens/`: `settings_screen.dart`, `welcome_onboarding_screen.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
- **`AppRoutes.settings` (`/settings`):** يفتح `SettingsScreen(onOpenBackupRestore: () => context.push(AppRoutes.backupRestore))`.
- **`WelcomeOnboardingScreen`:** ليست مسجلة في `GoRouter`؛ يعرضها `StockSalesApp` في `lib/app/app.dart` كشاشة `home` عندما `onboardingCompletedProvider.value == false`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات
- **`AppSettingsState`:** `{int activeUserId, bool requireReceiptDocument, String currency, int schemaVersion, bool onboardingCompleted = false, DateTime? lastBackupAt, int salesWarehouseId = 1, bool enableCentralWorkingDate = true, bool enableOperationDateReminder = true, bool enableLowStockAlerts = true}`.
- **`LocalUser`** (من `core/domain/local_user.dart`): `{int id, String displayName, bool isActive}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | الوظيفة والقيود | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `GetUsersUseCase` | جلب جميع المستخدمين (النشطون أولاً ثم حسب `id`) | — |
| `CreateUserUseCase` | إضافة مستخدم محلي نشط بعد تنظيف الاسم | `ValidationFailure` |
| `RenameUserUseCase` | تعديل `displayName` لمستخدم موجود بعد منع الفراغ | `NotFoundFailure`, `ValidationFailure('أدخل اسم المستخدم.')` |
| `SetActiveUserUseCase` | تعيين `active_user_id` لمستخدم موجود ونشط | `NotFoundFailure`, `InactiveEntityFailure` |
| `ToggleUserActiveUseCase` | تفعيل/تعطيل مستخدم مع منع تعطيل المستخدم النشط حالياً | `NotFoundFailure`, `ValidationFailure('لا يمكن تعطيل المستخدم النشط حالياً.')` |
| `DeleteUserUseCase` | حذف مستخدم غير نشط حالياً وغير مرتبط بأي حركة في `sales` / `stock_movements` / `cash_transactions` | `NotFoundFailure`, `ValidationFailure`, `CannotDeleteReferencedRecordFailure` |
| `GetAppSettingsUseCase` | قراءة `AppSettingsState` | — |
| `SetRequireReceiptDocumentUseCase` | تفعيل/تعطيل إلزامية إرفاق مستند عند التوريد | — |
| `CompleteOnboardingUseCase` | يتحقق من الاسم غير الفارغ، يسمي `settings.activeUserId`، ويضبط `onboarding_completed = true` | `ValidationFailure('أدخل اسم المستخدم.')` |
| `SetSalesWarehouseUseCase` | يتحقق من وجود ونشاط المخزن في `warehouses` ويحفظ `sales_warehouse_id` | `NotFoundFailure` |
| `SetCentralWorkingDateEnabledUseCase` | تفعيل/تعطيل بطاقة التاريخ المركزي في الرئيسية | — |
| `SetOperationDateReminderEnabledUseCase` | تفعيل/تعطيل شريط تذكير التاريخ داخل شاشات العمليات | — |
| `SetLowStockAlertsEnabledUseCase` | تفعيل/تعطيل تنبيهات انخفاض المخزون في الرئيسية والمخزون من الإعدادات فقط | — |

### 4.3 واجهة المستودع (`SettingsRepository`)
`getUsers()`, `getUserById(userId)`, `createUser(displayName)`, `renameUser({userId, displayName})`, `setUserActive({userId, isActive})`, `hasLedgerReferences(userId)`, `deleteUser(userId)`, `getAppSettings()`, `setActiveUserId(userId)`, `setRequireReceiptDocument(required)`, `setOnboardingCompleted(completed)`, `isActiveWarehouseExists(warehouseId)`, `setSalesWarehouseId(warehouseId)`, `setEnableCentralWorkingDate(enabled)`, `setEnableOperationDateReminder(enabled)`, `setEnableLowStockAlerts(enabled)`.

---

## 5. قاعدة البيانات (`SQLite`)
- **`users`:** `(id, display_name, is_active)` — البذرة الأولية: `(1, 'المستخدم الرئيسي', 1)`.
- **`app_settings`:** مفاتيح نصية: `'currency'`, `'schema_version'`, `'active_user_id'`, `'require_receipt_document'`, `'onboarding_completed'`, `'last_backup_at'`, `'sales_warehouse_id'`, `'enable_central_working_date'`, `'enable_operation_date_reminder'`, `'enable_low_stock_alerts'`.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/settings_providers.dart`:** `settingsDaoProvider`, `settingsRepositoryProvider`, وProviders لكل UseCase من الـ 13، بالإضافة إلى:
  - `onboardingCompletedProvider` (يراقب `settingsVersionProvider` ويعيد `bool`).
  - `salesWarehouseIdProvider`, `enableCentralWorkingDateProvider`, `enableOperationDateReminderProvider`, `enableLowStockAlertsProvider` (تراقب `settingsVersionProvider`).
- **في `presentation/controllers/settings_controller.dart`:**
  - `settingsControllerProvider` (`SettingsViewState(settings, users, warehouses)`): يراقب `warehousesVersionProvider` ويدير عمليات المستخدمين والمخازن (`createWarehouse`, `renameWarehouse`, `setSalesWarehouse`) وتبديلات السياسة (`setRequireReceiptDocument`, `setEnableCentralWorkingDate` مع تصفير `centralWorkingDateProvider` لليوم عند التعطيل، و`setEnableOperationDateReminder`, و`setEnableLowStockAlerts`)؛ ترجع كل عملية `String?` للخطأ أو `null` للنجاح.
  - عند إتمام `WelcomeOnboardingScreen._submit()` ترفع `settingsVersionProvider` وتعمل `ref.invalidate(onboardingCompletedProvider)` للانتقال تلقائياً إلى `MaterialApp.router`.

---

## 7. المزالق التقنية وملفات الـ Test Fakes (AI Pitfalls)
- **تنبيه حرج عند تعديل `SettingsRepository`:** أي إضافة أو تعديل على واجهة `SettingsRepository` يتطلب تحديث الـ Fakes في الملفات الخمسة التالية:
  1. `test/unit/features/settings/settings_usecases_test.dart`
  2. `test/unit/features/settings/complete_onboarding_usecase_test.dart`
  3. `test/widget/features/settings/settings_screen_test.dart`
  4. `test/widget/features/backup_restore/backup_restore_screen_test.dart`
  5. `test/widget/features/about/about_and_onboarding_test.dart`
- **بوابة الترحيب:** لا تجعل `WelcomeOnboardingScreen` تستخدم `GoRouter.go` لأن `onboardingCompletedProvider` هو الذي يبدّل جذر التطبيق داخل `StockSalesApp` تلقائياً.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/settings/settings_usecases_test.dart`, `test/unit/features/settings/complete_onboarding_usecase_test.dart`
- **Integration (SQLite):** `test/integration/features/settings/settings_sqlite_test.dart`
- **Widget:** `test/widget/features/settings/settings_screen_test.dart`, `test/widget/features/about/about_and_onboarding_test.dart`
