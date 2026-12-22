# توثيق فيتشر الخزنة (`cashbox`)

> **النطاق:** إدارة الرصيد النقدي المشتق للخزنة، الرصيد الافتتاحي الوحيد، المصروفات والإيداعات البنكية المفردة أو كدفعة ذرية في خطوة واحدة (`batch`)، المرفقات المتعددة، تفاصيل الحركات والتعديل المباشر مع التحقق من كامل التسلسل الزمني، قيود المبيعات التلقائية، والعكس التعويضي للحركات مع احتساب `balanceBefore` و`balanceAfter` لحظياً.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جدول `cash_transactions`، دفتر الخزنة (`CashLedgerEntry`)، وشاشات الخزنة والمصروف والإيداع البنكي والافتتاحي.
- **لا تملك:** فواتير المبيعات (في `sales` التي تستدعي `RecordSaleCashEntryUseCase` و`ReverseSaleCashEntryUseCase` داخل معاملتها) ولا ملفات المستندات (تفوّضها لـ `CommitPendingDocumentUseCase`).

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `cashbox_providers.dart`
- **Domain (`lib/features/cashbox/domain/`):**
  - `entities/`: `cash_direction.dart`, `cash_ledger_entry.dart`, `cash_outflow_batch_item_input.dart`, `cash_transaction_status.dart`, `cash_transaction_type.dart`, `cashbox_validation_messages.dart`
  - `repositories/`: `cashbox_repository.dart`
  - `usecases/`: `get_current_cash_balance_usecase.dart`, `has_cash_opening_balance_usecase.dart`, `get_cash_ledger_usecase.dart`, `get_cash_transaction_details_usecase.dart`, `post_cash_opening_balance_usecase.dart`, `post_cash_expense_usecase.dart`, `post_cash_expense_batch_usecase.dart`, `post_bank_deposit_usecase.dart`, `post_bank_deposit_batch_usecase.dart`, `update_cash_transaction_usecase.dart`, `record_sale_cash_entry_usecase.dart`, `update_sale_cash_entry_usecase.dart`, `reverse_cash_transaction_usecase.dart`, `reverse_sale_cash_entry_usecase.dart`
- **Data (`lib/features/cashbox/data/`):**
  - `datasources/`: `cashbox_dao.dart`
  - `repositories/`: `cashbox_repository_impl.dart`
- **Presentation (`lib/features/cashbox/presentation/`):**
  - `cashbox_routes.dart`
  - `providers/`: `cashbox_providers.dart`
  - `screens/`: `cashbox_screen.dart`, `cash_opening_screen.dart`, `cash_expense_screen.dart`, `bank_deposit_screen.dart`, `cash_transaction_details_screen.dart`
  - `widgets/`: `cashbox_back_button.dart`, `cashbox_date_time_field.dart`, `cashbox_error_banner.dart`, `cash_ledger_entry_card.dart`, `cash_outflow_form_scaffold.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)

| الثابت (`CashboxRoutes`) | المسار / الاسم | الشاشة | الموقع |
| --- | --- | --- | --- |
| `cashbox` (`AppRoutes.cashbox`) | `/cashbox` (`cashbox`) | `CashboxScreen` | التبويب الرابع في الشريط السفلي |
| `opening` | `/cashbox/opening` (`cashbox-opening`) | `CashOpeningScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `newExpense` | `/cashbox/expense/new` (`cashbox-expense-new`) | `CashExpenseScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `newBankDeposit` | `/cashbox/deposit/new` (`cashbox-deposit-new`) | `BankDepositScreen` | `rootNavigatorKey` (يدعم `?editId=`) |
| `transactionDetailsPattern` | `/cashbox/transactions/:id` (`cashbox-transaction-details`) | `CashTransactionDetailsScreen` | `rootNavigatorKey` |

- زر الرجوع الموحد: `CashboxBackButton`.
- الاختصارات السريعة في `HomeScreen` تفتح `/cashbox/expense/new` (`CashboxRoutes.newExpense`) و`/cashbox/deposit/new` (`CashboxRoutes.newBankDeposit`).

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`CashTransactionType`:**
  - `opening` (`'opening'` — `'رصيد افتتاحي'`) ← `in`
  - `sale` (`'sale'` — `'مبيعات'`) ← `in`
  - `expense` (`'expense'` — `'مصروف'`) ← `out`
  - `bankDeposit` (`'bank_deposit'` — `'إيداع بنكي'`) ← `out`
  - `correction` (`'correction'` — `'تصحيح'`) ← عكس اتجاه الأصل
- **`CashLedgerEntry`:** يحمل `{id, transactionType, direction, occurredAt, amount (Money), description?, saleId?, reversedId?, balanceBefore (Money), balanceAfter (Money), createdByUserId, createdByDisplayName, status, createdAt, attachment?, attachments}` مع `effectiveAttachments`.
  - `isReversible`: `status == posted && transactionType != correction && amount.isPositive`.
  - `canReverseFromCashbox`: `isReversible && transactionType != sale` (المبيعات تُعكس من شاشة الفاتورة فقط).
  - `canBeEdited`: `status == posted && transactionType != correction && transactionType != sale`.
- **`CashOutflowBatchItemInput`:** `{Money amount, String? description, List<PendingDocumentDraft> documentDrafts}`.

### 4.2 حالات الاستخدام (`UseCases`)

| UseCase | السلوك والقواعد | الأخطاء المتوقعة (`AppFailure`) |
| --- | --- | --- |
| `GetCurrentCashBalanceUseCase` | الرصيد الحالي للخزنة (`SUM(in) - SUM(out)`) | — |
| `HasCashOpeningBalanceUseCase` | وجود سجل `opening` بحالة `posted` أو `reversed` | — |
| `GetCashLedgerUseCase` | استرجاع الحركات مرتبة الأحدث أولاً `(occurred_at DESC, id DESC)` مع احتساب `balanceBefore`/`balanceAfter` بترتيب تصاعدي `(occurred_at ASC, id ASC)` قبل العكس وتطبيق التصفح، مع المرفقات المتعددة | — |
| `GetCashTransactionDetailsUseCase` | جلب تفاصيل حركة واحدة مع الرصيد قبل/بعد والمرفقات المتعددة | `NotFoundFailure` |
| `PostCashOpeningBalanceUseCase` | يسجل الرصيد الافتتاحي الوحيد للخزنة (`amount >= 0`) | `InvalidAmountFailure`, `DuplicateOpeningBalanceFailure(cashbox)` |
| `PostCashExpenseUseCase` | مصروف (`amount > 0` + `description` إجباري) + فحص زمني للرصيد + تثبيت المرفقات المتعددة | `InvalidAmountFailure`, `ValidationFailure('empty_expense_description')`, `ZeroOpeningConfirmationRequiredFailure(cashbox)`, `InsufficientCashFailure` |
| `PostCashExpenseBatchUseCase` | دفعة مصروفات مستقلة في معاملة SQLite واحدة ذرية؛ ترفض الدفعة كاملة إذا تسبب أي بند برصيد سالب | `ValidationFailure`, `InvalidAmountFailure`, `ZeroOpeningConfirmationRequiredFailure(cashbox)`, `InsufficientCashFailure` |
| `PostBankDepositUseCase` | إيداع بنكي (`amount > 0` + وصف اختياري) + فحص زمني للرصيد + تثبيت المرفقات المتعددة | `InvalidAmountFailure`, `ZeroOpeningConfirmationRequiredFailure(cashbox)`, `InsufficientCashFailure` |
| `PostBankDepositBatchUseCase` | دفعة إيداعات بنكية مستقلة في معاملة SQLite واحدة ذرية | `ValidationFailure`, `InvalidAmountFailure`, `ZeroOpeningConfirmationRequiredFailure(cashbox)`, `InsufficientCashFailure` |
| `UpdateCashTransactionUseCase` | تعديل مباشر في نفس السجل (`opening`/`expense`/`bank_deposit`) مع إعادة محاكاة كامل الجدول الزمني لمنع أي رصيد سالب وتنظيف الملفات المحذوفة بعد Commit | `ValidationFailure`, `InvalidAmountFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `RecordSaleCashEntryUseCase` | يستدعى داخل `tx` لـ `CreateAndPostSaleUseCase` لإنشاء قيد `sale` | `ZeroOpeningConfirmationRequiredFailure(cashbox)` |
| `UpdateSaleCashEntryUseCase` | يستدعى داخل `tx` لـ `UpdateSaleUseCase` لتحديث قيد `sale` مع إعادة محاكاة التسلسل الزمني للخزنة | `InvalidAmountFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `ReverseCashTransactionUseCase` | يعكس حركة يدوية بإضافة سطر `'correction'` معاكس ويرفض إن سبب رصيداً سالباً | `AlreadyReversedFailure`, `InsufficientCashFailure`, `NotFoundFailure` |
| `ReverseSaleCashEntryUseCase` | يستدعى داخل `tx` لـ `ReverseSaleUseCase` لعكس قيد البيع المرتبط بـ `saleId` | `AlreadyReversedFailure`, `InsufficientCashFailure`, `NotFoundFailure` |

---

## 5. قاعدة البيانات (`SQLite`)
- **الجدول:** `cash_transactions` + ربط اختياري بـ `documents.cash_transaction_id`.
- **الفهارس والـ Triggers:**
  - `idx_cash_transactions_single_opening` (فهرس جزئي فريد يمنع أكثر من رصيد افتتاحي واحد للخزنة).
  - `idx_cash_transactions_sale_id`, `idx_cash_transactions_reversed_id` (فريدة).
  - `trg_cash_transactions_positive_amount_insert` / `_update`: تمنع `amount_minor <= 0` لغير `'opening'`.
- **إعادة احتساب الأرصدة التراكمية:** `balanceBefore` و`balanceAfter` يُحسبان ديناميكياً وبحتمية في الاستعلام بترتيب تصاعدي `(occurred_at ASC, id ASC)` بعد أي عملية أو عكس حتى لو أُدخلت حركة بتاريخ ماضٍ، ثم تُعكس قائمة العرض لتُرجع الأحدث أولاً `(occurred_at DESC, id DESC)`.

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/cashbox_providers.dart`:** `cashboxDaoProvider`, `cashboxRepositoryProvider`, وProviders لكل UseCase من الـ 14 (بما فيها الدفعات والتفاصيل والتعديل وتعديل قيد البيع).
- **في `presentation/providers/cashbox_providers.dart`:**
  - `cashLedgerFilterProvider` (فلتر النوع واليوم وحد الصفحة `defaultPageSize = 50`)
  - `cashBalanceProvider` ← يراقب `cashboxVersionProvider`
  - `hasCashOpeningBalanceProvider` ← يراقب `cashboxVersionProvider`
  - `cashLedgerProvider` (`AsyncNotifierProvider<CashLedgerNotifier, List<CashLedgerEntry>>`) و`cashTransactionDetailsProvider.family(id)` ← تراقبان `cashboxVersionProvider`
  - الدوال المساعدة: `invalidateCashboxReadState(Ref)` و`invalidateCashboxProviders(WidgetRef)` ترفعان `cashboxVersionProvider`.

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **وصف المصروف إجباري، ووصف الإيداع البنكي اختياري:** `PostCashExpenseUseCase` يرمي `ValidationFailure('empty_expense_description')` إذا خلا الوصف، بينما `PostBankDepositUseCase` يسمح بتركه فارغاً.
- **العملة الموحدة:** استخدم `money.format()` الذي يُخرج `'... ر.ي'` ولا تكتب `'YER'` في واجهات الخزنة.
- **ترابط البيع والخزنة:** منع عكس قيود `sale` مباشرة من واجهة الخزنة يحافظ على تطابق الدفتر مع الفواتير والمخزون.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/cashbox/cashbox_usecases_test.dart`
- **Integration (SQLite):** `test/integration/features/cashbox/cashbox_repository_integration_test.dart`
- **Widget:** `test/widget/features/cashbox/cashbox_screens_test.dart`
