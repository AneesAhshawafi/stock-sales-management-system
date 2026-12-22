# توثيق فيتشر الشاشة الرئيسية (`home`)

> **النطاق:** لوحة المتابعة اليومية المختصرة التي تجمّع بطاقة التاريخ المركزي للعمليات (قابل للإخفاء من الإعدادات)، رصيد الخزنة الحالي، عدد المنتجات النشطة، تنبيهات انخفاض المخزون، والاختصارات السريعة للعمليات اليومية دون طبقة `data/` مستقلة.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** كيان `HomeDashboardSummary` وحالة الاستخدام التجميعية `GetHomeDashboardSummaryUseCase` ومزود `homeControllerProvider` وشاشة `HomeScreen`.
- **لا تملك طبقة `data/`:** تقرأ مباشرة عبر حالات استخدام من `cashbox` و`inventory` و`settings`.
- **تستبعد:** أي مؤشرات أرباح أو تكلفة مبيعات (COGS) تطبيقاً لقرار نطاق النظام.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `home_providers.dart`
- **Domain (`lib/features/home/domain/`):**
  - `entities/`: `home_dashboard_summary.dart`
  - `usecases/`: `get_home_dashboard_summary_usecase.dart`
- **Presentation (`lib/features/home/presentation/`):**
  - `providers/`: `home_controller.dart`
  - `screens/`: `home_screen.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
- **المسار الأساسي:** `AppRoutes.home` (`/`)، الاسم `AppRoutes.homeName` (`'home'`)، التبويب الأول في `AppShellScaffold`.
- **أزرار شريط التطبيق (`AppBar`):**
  - زر `leading` (`LucideIcons.panelRightOpen`, `tooltip: 'القائمة الجانبية'`) يستدعي `AppShellScaffold.openDrawer(context)`.
  - زر `actions` (`LucideIcons.menu`, `tooltip: 'المزيد'`) ينتقل عبر `context.push(AppRoutes.more)`.
- **الاختصارات السريعة (`_QuickShortcutsGrid`):**
  - `بيع جديد` ← `context.push('/sales/new')`
  - `توريد` ← `context.push('/stock/receipt')`
  - `تصريف` ← `context.push('/stock/issue')`
  - `تحويل مخزني` ← `context.push('/stock/transfer')`
  - `مصروف` ← `context.push('/cashbox/expense/new')`
  - `إيداع بنكي` ← `context.push('/cashbox/deposit/new')`
  - `تقرير اليوم` ← `context.go(AppRoutes.reports)`

---

## 4. الكيانات وحالات الاستخدام (Domain)
- **`HomeDashboardSummary`:** `{Money cashBalance, int activeProductsCount, List<ProductStockSummary> lowStockAlerts, String activeUserDisplayName, DateTime? lastBackupAt, bool enableCentralWorkingDate = true, bool enableLowStockAlerts = true}`.
- **`GetHomeDashboardSummaryUseCase`:**
  - ينفّذ بالتوازي: `GetCurrentCashBalanceUseCase()`, `GetStockSummariesUseCase(activeOnly: true)`, `GetAppSettingsUseCase()`, `GetUsersUseCase()`.
  - يمرّر `settings.enableCentralWorkingDate` لعرض/إخفاء بطاقة التاريخ المركزي `_CentralWorkingDateCard` المرتبطة بمزوّد الجلسة `centralWorkingDateProvider` (مع تنبيه وزر `العودة لليوم` عند اختلافه عن تاريخ اليوم الفعلي).
  - يمرّر `settings.enableLowStockAlerts` ويرشّح `lowStockAlerts` فقط عندما يكون التفعيل من الإعدادات `true` وحين `item.isLowStock == true`.
  - في الواجهة (`HomeScreen`) يختفي قسم `_LowStockAlertsSection` تماماً إذا كانت التنبيهات معطلة من الإعدادات أو إذا كانت `lowStockAlerts` فارغة (دون عرض بطاقة فارغة).
  - يطابق `settings.activeUserId` مع قائمة المستخدمين لاستخراج `activeUserDisplayName` (مع الرجوع إلى `LocalUser.defaultPrimaryDisplayName`).

---

## 5. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/home_providers.dart`:** `getHomeDashboardSummaryUseCaseProvider`.
- **في `presentation/providers/home_controller.dart`:**
  - `homeControllerProvider` (`AsyncNotifierProvider<HomeController, HomeDashboardSummary>`).
  - يراقب (`ref.watch`) **جميع العدّادات الخمسة**: `catalogVersionProvider`, `inventoryVersionProvider`, `cashboxVersionProvider`, `salesVersionProvider`, `settingsVersionProvider` كي يتحدث تلقائياً عند أي تغيير في أي فتشر.
  - يدعم `RefreshIndicator` بالسحب للأسفل عبر `refresh()`.

---

## 6. المزالق التقنية (AI Pitfalls)
- انتبه لمسار اختصار `مصروف`: المسار الصحيح في `GoRouter` هو `CashboxRoutes.newExpense` (`/cashbox/expense/new`) وليس `/cashbox/expense`.
- عند اختبار `HomeScreen` تذكّر أن أي تغييرات في مزودات `catalogVersionProvider` تنعكس تلقائياً لأن `HomeController.build` يراقبها.

---

## 7. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/home/home_usecase_test.dart`
- **Widget:** `test/widget/features/home/home_screen_test.dart`
