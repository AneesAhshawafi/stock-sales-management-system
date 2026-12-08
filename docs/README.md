# دليل التوثيق المعماري لمشروع «مِداد المحاسبي» (`docs/`)

> **الغرض من هذا الدليل:** مرجع سريع ومضغوط موجّه للذكاء الاصطناعي والمطوّرين، يحتوي على مجلد مستقل وملف `.md` شامل لكل Feature، بحيث يمكنك فهم أي وحدة وتعديلها أو تشخيص أعطالها **دون قراءة عشرات ملفات الكود المصدري في `lib/`**.

---

## 1. ثوابت المشروع الحاكمة (Global Invariants)

- **الاسم الرسمي:** `مِداد المحاسبي` (`assets/logo/logo.png`، خط `Cairo` المدمج، RTL عربي كامل `Locale('ar')`).
- **العملة الموحدة:** `ر.ي` (`Money.currencySymbolAr`) في جميع الواجهات وتقارير PDF؛ ولا تُعرض `YER` للمستخدم.
- **حسابات دقيقة بدون `double`/`REAL`:** المبالغ بـ `Money` (`1 minor = 1 YER`) والكميات بـ `ScaledQuantity` (`scale = 1000` = 3 منازل عشرية)، وجميع أعمدة SQLite من نوع `INTEGER` أو `TEXT`.
- **Clean Architecture الصارمة:**
  - `domain/` ← Pure Dart فقط (ممنوع Flutter/SQLite/`dart:io`).
  - `presentation/` ← يعتمد على `UseCases` و`entities` فقط (ممنوع استيراد `data/` أو `domain/repositories/` أو SQLite).
  - الربط والـ Providers المركزية ← داخل `lib/core/di/<feature>_providers.dart`.

---

## 2. فهرس التوجيه السريع للذكاء الاصطناعي (Quick Lookup Map)

| إذا كانت المهمة تتعلق بـ... | المسارات / الجداول الرئيسية | اقرأ هذا الملف أولاً |
| --- | --- | --- |
| **البنية المشتركة، المال، الكميات، الأخطاء، القاعدة، التنقل، السمة** | `lib/core/**`, `lib/app/app.dart`, `tool/check_architecture.dart` | [core/core.md](core/core.md) |
| **المنتجات ووحدات القياس** | `/products`, `/products/new`, `/products/:id/edit`, `/units` • `products`, `units` | [products_units/products_units.md](products_units/products_units.md) |
| **المخزون، المخازن المتعددة، التحويل المخزني، التفاصيل، التعديل** | `/stock`, `/stock/opening`, `/stock/receipt`, `/stock/issue`, `/stock/transfer`, `/stock/ledger`, `/stock/movements/:id` • `warehouses`, `stock_movements`, `stock_movement_lines` | [inventory/inventory.md](inventory/inventory.md) |
| **فواتير المبيعات والربط بالمخزن والتعديل والمرفقات** | `/sales`, `/sales/new` (`?editId=`), `/sales/:id` • `sales`, `sale_lines` | [sales/sales.md](sales/sales.md) |
| **الخزنة، الدفعات، الافتتاحي، المصروفات، الإيداعات، التفاصيل والتعديل** | `/cashbox`, `/cashbox/opening`, `/cashbox/expense/new`, `/cashbox/deposit/new`, `/cashbox/transactions/:id` • `cash_transactions` | [cashbox/cashbox.md](cashbox/cashbox.md) |
| **ماسح المستندات أوفلاين، القص، التخزين المحلي** | `DocumentScannerEditorScreen`, `DocumentCropOverlay` • `documents` | [documents/documents.md](documents/documents.md) |
| **التقارير (المدى الزمني، التصفية، إحصائيات الباقي، ومعاينة PDF)** | `/reports`, `ReportPdfPreviewScreen` • `PdfReportGenerator` | [reports/reports.md](reports/reports.md) |
| **الشاشة الرئيسية، البطاقات الملخصة، الاختصارات السريعة** | `/` (`HomeScreen`, `GetHomeDashboardSummaryUseCase`) | [home/home.md](home/home.md) |
| **الإعدادات، المستخدمون المحليون، الترحيب لأول تشغيل** | `/settings`, `WelcomeOnboardingScreen` • `users`, `app_settings` | [settings/settings.md](settings/settings.md) |
| **النسخ الاحتياطي والاستعادة (`.ssmsbackup` وSAF)** | `/backup-restore` • `BackupArchiveService`, `SafBackupGateway` | [backup_restore/backup_restore.md](backup_restore/backup_restore.md) |
| **شاشات «عن التطبيق» و«عن المطوّر» والتواصل الخارجي** | `/about-app`, `/about-developer` • `AppDrawer`, `ExternalLinkLauncher` | [about/about.md](about/about.md) |

---

## 3. الوثائق المرجعية والتاريخية الأصلية (محفوظة كما هي)

- **قرارات البنية (`docs/adr/`):**
  - [ADR-001: Clean Architecture](adr/ADR-001-clean-architecture.md)
  - [ADR-002: Money, Quantity & Invoices](adr/ADR-002-money-quantity-and-invoices.md)
  - [ADR-003: Stock/Cash Rules & Reversals](adr/ADR-003-stock-cash-rules-and-reversals.md)
  - [ADR-004: Offline Document Scanner](adr/ADR-004-offline-document-scanner.md)
  - [ADR-005: SAF Backup & Restore](adr/ADR-005-saf-backup-restore.md)
- **المواصفات الأصلية:**
  - [تحليل وتصميم قاعدة البيانات](database_analysis.md)
  - [مواصفات الواجهات وتجربة المستخدم](ui_ux_specification.md)
  - [دليل الهوية البصرية](visual_identity_guide.md)
  - [خطة التنفيذ الأولية](implementation_plan_agent_prompt.md)

---

## 4. بوابة التحقق القياسية بعد أي تعديل

```powershell
dart format lib test tool
dart run tool/check_architecture.dart
flutter analyze --fatal-infos
flutter test
```

> **ملاحظة ويندوز:** تجنّب تشغيل `dart format .` عند وجود مجلد `build/` حتى لا يتعثر بحد طول المسار `MAX_PATH`، واستعض عنه بـ `dart format lib test tool`.
