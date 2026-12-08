import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_ledger_entry.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_outflow_batch_item_input.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cashbox_validation_messages.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_cash_ledger_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_cash_transaction_details_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/has_cash_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_bank_deposit_batch_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_bank_deposit_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_expense_batch_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_expense_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_cash_transaction_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/update_cash_transaction_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

class _FakeTx implements TransactionContext {}

class _FakeCashboxRepository implements CashboxRepository {
  int activeUserId = 1;
  Money balance = Money.zero;
  bool openingSet = false;
  final List<CashLedgerEntry> entries = <CashLedgerEntry>[];
  int _nextId = 1;

  int? lastCreatedByUserId;
  DateTime? lastOccurredAt;
  String? lastDescription;
  PendingDocumentDraft? lastDraft;
  bool? lastAdoptZero;
  int? lastSaleId;
  int? lastTransactionId;
  String? lastReason;

  @override
  Future<int> getActiveUserId({TransactionContext? tx}) async => activeUserId;

  @override
  Future<Money> getCurrentBalance({TransactionContext? tx}) async => balance;

  @override
  Future<bool> hasOpeningBalance({TransactionContext? tx}) async => openingSet;

  @override
  Future<CashLedgerEntry> postOpeningBalance({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (openingSet) {
      throw const DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.cashbox,
      );
    }
    openingSet = true;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastCreatedByUserId = createdByUserId;
    final before = balance;
    balance = balance + amount;
    final entry = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.opening,
      direction: CashDirection.inDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: null,
      reversedId: null,
      balanceBefore: before,
      balanceAfter: balance,
      createdByUserId: createdByUserId ?? activeUserId,
      createdByDisplayName: 'مستخدم #$createdByUserId',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(entry);
    return entry;
  }

  List<CashOutflowBatchItemInput>? lastBatchItems;
  Money? lastUpdatedAmount;

  @override
  Future<CashLedgerEntry> postExpense({
    required Money amount,
    required DateTime occurredAt,
    required String description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastDraft =
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first);
    lastAdoptZero = adoptZeroOpeningIfMissing;
    lastCreatedByUserId = createdByUserId;
    if (!openingSet) {
      if (!adoptZeroOpeningIfMissing) {
        throw const ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.cashbox,
        );
      }
      openingSet = true;
    }
    if (balance < amount) {
      throw InsufficientCashFailure(
        availableBalance: balance,
        requestedAmount: amount,
      );
    }
    final before = balance;
    balance = balance - amount;
    final entry = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.expense,
      direction: CashDirection.outDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: null,
      reversedId: null,
      balanceBefore: before,
      balanceAfter: balance,
      createdByUserId: createdByUserId ?? activeUserId,
      createdByDisplayName: 'مستخدم #$createdByUserId',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<List<CashLedgerEntry>> postExpenseBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastBatchItems = items;
    lastOccurredAt = occurredAt;
    lastAdoptZero = adoptZeroOpeningIfMissing;
    lastCreatedByUserId = createdByUserId;
    final out = <CashLedgerEntry>[];
    for (final item in items) {
      out.add(
        await postExpense(
          amount: item.amount,
          occurredAt: occurredAt,
          description: item.description ?? '',
          documentDrafts: item.documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
          createdByUserId: createdByUserId,
          tx: tx,
        ),
      );
    }
    return out;
  }

  @override
  Future<CashLedgerEntry> postBankDeposit({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastDraft =
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first);
    lastAdoptZero = adoptZeroOpeningIfMissing;
    lastCreatedByUserId = createdByUserId;
    if (!openingSet) {
      if (!adoptZeroOpeningIfMissing) {
        throw const ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.cashbox,
        );
      }
      openingSet = true;
    }
    if (balance < amount) {
      throw InsufficientCashFailure(
        availableBalance: balance,
        requestedAmount: amount,
      );
    }
    final before = balance;
    balance = balance - amount;
    final entry = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.bankDeposit,
      direction: CashDirection.outDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: null,
      reversedId: null,
      balanceBefore: before,
      balanceAfter: balance,
      createdByUserId: createdByUserId ?? activeUserId,
      createdByDisplayName: 'مستخدم #$createdByUserId',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<List<CashLedgerEntry>> postBankDepositBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastBatchItems = items;
    lastOccurredAt = occurredAt;
    lastAdoptZero = adoptZeroOpeningIfMissing;
    lastCreatedByUserId = createdByUserId;
    final out = <CashLedgerEntry>[];
    for (final item in items) {
      out.add(
        await postBankDeposit(
          amount: item.amount,
          occurredAt: occurredAt,
          description: item.description,
          documentDrafts: item.documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
          createdByUserId: createdByUserId,
          tx: tx,
        ),
      );
    }
    return out;
  }

  @override
  Future<CashLedgerEntry?> getCashTransactionDetails(
    int transactionId, {
    TransactionContext? tx,
  }) async {
    lastTransactionId = transactionId;
    for (final e in entries) {
      if (e.id == transactionId) return e;
    }
    return null;
  }

  @override
  Future<CashLedgerEntry> updateCashTransaction({
    required int transactionId,
    required Money amount,
    required DateTime occurredAt,
    String? description,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    TransactionContext? tx,
  }) async {
    lastTransactionId = transactionId;
    lastUpdatedAmount = amount;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    final idx = entries.indexWhere((e) => e.id == transactionId);
    if (idx == -1) throw const NotFoundFailure();
    final updated = entries[idx].copyWith(
      amount: amount,
      occurredAt: occurredAt,
      description: description,
      clearDescription: description == null,
    );
    entries[idx] = updated;
    return updated;
  }

  @override
  Future<CashLedgerEntry> updateSaleCashEntry({
    required int saleId,
    required Money newAmount,
    required DateTime occurredAt,
    String? description,
    required TransactionContext tx,
  }) async {
    lastSaleId = saleId;
    lastUpdatedAmount = newAmount;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    final idx = entries.indexWhere((e) => e.saleId == saleId);
    if (idx == -1) throw const NotFoundFailure();
    final updated = entries[idx].copyWith(
      amount: newAmount,
      occurredAt: occurredAt,
      description: description,
    );
    entries[idx] = updated;
    return updated;
  }

  @override
  Future<CashLedgerEntry> recordSaleCashEntry({
    required int saleId,
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required int createdByUserId,
    required bool adoptZeroOpeningIfMissing,
    required TransactionContext tx,
  }) async {
    lastSaleId = saleId;
    lastOccurredAt = occurredAt;
    lastDescription = description;
    lastCreatedByUserId = createdByUserId;
    lastAdoptZero = adoptZeroOpeningIfMissing;
    if (!openingSet) {
      if (!adoptZeroOpeningIfMissing) {
        throw const ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.cashbox,
        );
      }
      openingSet = true;
    }
    final before = balance;
    balance = balance + amount;
    final entry = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.sale,
      direction: CashDirection.inDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: saleId,
      reversedId: null,
      balanceBefore: before,
      balanceAfter: balance,
      createdByUserId: createdByUserId,
      createdByDisplayName: 'مستخدم #$createdByUserId',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<CashLedgerEntry> reverseCashTransaction({
    required int transactionId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    lastTransactionId = transactionId;
    lastOccurredAt = occurredAt;
    lastReason = reason;
    lastCreatedByUserId = createdByUserId;
    final idx = entries.indexWhere((e) => e.id == transactionId);
    if (idx == -1) throw const NotFoundFailure();
    final original = entries[idx];
    if (original.status == CashTransactionStatus.reversed) {
      throw const AlreadyReversedFailure();
    }
    final flipped = original.direction.flipped;
    if (flipped == CashDirection.outDirection && balance < original.amount) {
      throw InsufficientCashFailure(
        availableBalance: balance,
        requestedAmount: original.amount,
      );
    }
    entries[idx] = original.copyWith(status: CashTransactionStatus.reversed);
    final before = balance;
    balance = flipped == CashDirection.inDirection
        ? balance + original.amount
        : balance - original.amount;
    final correction = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.correction,
      direction: flipped,
      occurredAt: occurredAt,
      amount: original.amount,
      description: reason,
      saleId: null,
      reversedId: transactionId,
      balanceBefore: before,
      balanceAfter: balance,
      createdByUserId: createdByUserId ?? activeUserId,
      createdByDisplayName: 'مستخدم #$createdByUserId',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(correction);
    return correction;
  }

  @override
  Future<CashLedgerEntry> reverseSaleCashEntry({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    lastSaleId = saleId;
    final match = entries.where((e) => e.saleId == saleId).firstOrNull;
    if (match == null) throw const NotFoundFailure();
    return reverseCashTransaction(
      transactionId: match.id,
      occurredAt: occurredAt,
      reason: reason,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }

  @override
  Future<List<CashLedgerEntry>> getCashLedger({
    CashTransactionType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    return entries
        .where((e) => type == null || e.transactionType == type)
        .skip(offset)
        .take(limit)
        .toList(growable: false);
  }
}

void main() {
  group('Cashbox domain enums & entities', () {
    test('parses DB values and flips directions accurately', () {
      expect(
        CashTransactionType.fromDbValue('bank_deposit'),
        CashTransactionType.bankDeposit,
      );
      expect(
        () => CashTransactionType.fromDbValue('unknown'),
        throwsArgumentError,
      );

      expect(CashDirection.fromDbValue('in'), CashDirection.inDirection);
      expect(CashDirection.fromDbValue('out'), CashDirection.outDirection);
      expect(CashDirection.inDirection.flipped, CashDirection.outDirection);
      expect(CashDirection.outDirection.flipped, CashDirection.inDirection);
      expect(() => CashDirection.fromDbValue('bad'), throwsArgumentError);

      expect(
        CashTransactionStatus.fromDbValue('reversed'),
        CashTransactionStatus.reversed,
      );
      expect(
        () => CashTransactionStatus.fromDbValue('invalid'),
        throwsArgumentError,
      );
    });

    test(
      'CashLedgerEntry reversal flags prevent UI sale/correction reversals',
      () {
        final now = DateTime(2026, 12, 4, 10, 0);
        final base = CashLedgerEntry(
          id: 1,
          transactionType: CashTransactionType.expense,
          direction: CashDirection.outDirection,
          occurredAt: now,
          amount: const Money(500),
          description: 'كهرباء',
          saleId: null,
          reversedId: null,
          balanceBefore: const Money(5000),
          balanceAfter: const Money(4500),
          createdByUserId: 1,
          createdByDisplayName: 'المستخدم الرئيسي',
          status: CashTransactionStatus.posted,
          createdAt: now,
        );

        expect(base.isReversible, isTrue);
        expect(base.canReverseFromCashbox, isTrue);

        final saleEntry = base.copyWith(
          transactionType: CashTransactionType.sale,
          direction: CashDirection.inDirection,
          saleId: 10,
        );
        expect(saleEntry.isReversible, isTrue);
        expect(saleEntry.canReverseFromCashbox, isFalse);

        final correctionEntry = base.copyWith(
          transactionType: CashTransactionType.correction,
          reversedId: 1,
        );
        expect(correctionEntry.isReversible, isFalse);
        expect(correctionEntry.canReverseFromCashbox, isFalse);

        final zeroOpening = base.copyWith(
          transactionType: CashTransactionType.opening,
          direction: CashDirection.inDirection,
          amount: Money.zero,
        );
        expect(zeroOpening.isReversible, isFalse);
        expect(zeroOpening.canReverseFromCashbox, isFalse);
      },
    );
  });

  group('Cashbox UseCases & validation rules', () {
    late _FakeCashboxRepository repo;
    late _FixedClock clock;

    setUp(() {
      repo = _FakeCashboxRepository();
      clock = _FixedClock(DateTime(2026, 12, 4, 10, 30));
    });

    test(
      'PostCashOpeningBalanceUseCase allows >= 0 once and rejects < 0',
      () async {
        final postOpening = PostCashOpeningBalanceUseCase(repo, clock);
        final hasOpening = HasCashOpeningBalanceUseCase(repo);
        final getBalance = GetCurrentCashBalanceUseCase(repo);

        await expectLater(
          postOpening(amount: const Money(-1)),
          throwsA(
            isA<InvalidAmountFailure>().having(
              (e) => e.message,
              'message',
              AppErrorMessages.amountMustBeNonNegative,
            ),
          ),
        );
        await expectLater(
          postOpening(amount: const Money(100), createdByUserId: 0),
          throwsA(isA<ValidationFailure>()),
        );

        expect(await hasOpening(), isFalse);
        repo.activeUserId = 3;
        final opening = await postOpening(
          amount: Money.zero,
          description: '   ',
        );
        expect(opening.amount, Money.zero);
        expect(opening.description, isNull);
        expect(opening.createdByUserId, 3);
        expect(opening.occurredAt, clock.now());
        expect(await hasOpening(), isTrue);
        expect(await getBalance(), Money.zero);

        await expectLater(
          postOpening(amount: const Money(5000)),
          throwsA(
            isA<DuplicateOpeningBalanceFailure>().having(
              (e) => e.target,
              'target',
              OpeningBalanceTarget.cashbox,
            ),
          ),
        );
      },
    );

    test(
      'PostCashExpenseUseCase rejects amount <= 0 and empty description',
      () async {
        final postExpense = PostCashExpenseUseCase(repo, clock);
        repo.openingSet = true;
        repo.balance = const Money(10000);

        for (final badAmount in <Money>[Money.zero, const Money(-500)]) {
          await expectLater(
            postExpense(amount: badAmount, description: 'إيجار'),
            throwsA(
              isA<InvalidAmountFailure>().having(
                (e) => e.message,
                'message',
                AppErrorMessages.amountMustBePositive,
              ),
            ),
          );
        }

        for (final badDesc in <String>['', '   ', '\n\t']) {
          await expectLater(
            postExpense(amount: const Money(500), description: badDesc),
            throwsA(
              isA<ValidationFailure>().having(
                (e) => e.message,
                'message',
                CashboxValidationMessages.emptyExpenseDescription,
              ),
            ),
          );
        }

        const draft = PendingDocumentDraft(
          tempFilePath: '/tmp/exp.jpg',
          documentType: DocumentType.expenseReceipt,
        );
        final entry = await postExpense(
          amount: const Money(1500),
          description: '  فاتورة كهرباء  ',
          documentDraft: draft,
        );
        expect(entry.amount, const Money(1500));
        expect(entry.description, 'فاتورة كهرباء');
        expect(entry.createdByUserId, 1);
        expect(repo.lastDraft, draft);
      },
    );

    test('PostBankDepositUseCase rejects amount <= 0 and allows optional description', () async {
      final postDeposit = PostBankDepositUseCase(repo, clock);
      repo.openingSet = true;
      repo.balance = const Money(20000);

      await expectLater(
        postDeposit(amount: Money.zero),
        throwsA(isA<InvalidAmountFailure>()),
      );
      await expectLater(
        postDeposit(amount: const Money(-100)),
        throwsA(isA<InvalidAmountFailure>()),
      );

      final entry = await postDeposit(
        amount: const Money(5000),
        description: '  ',
      );
      expect(entry.transactionType, CashTransactionType.bankDeposit);
      expect(entry.description, isNull);
      expect(entry.balanceAfter, const Money(15000));
    });

    test('RecordSaleCashEntryUseCase enforces linked saleId > 0 (no manual sale entry without invoice)', () async {
      final recordSale = RecordSaleCashEntryUseCase(repo, clock);
      final tx = _FakeTx();

      await expectLater(
        recordSale(
          saleId: 0,
          amount: const Money(1000),
          description: 'بيع',
          createdByUserId: 1,
          adoptZeroOpeningIfMissing: true,
          tx: tx,
        ),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        recordSale(
          saleId: 42,
          amount: Money.zero,
          description: 'بيع',
          createdByUserId: 1,
          adoptZeroOpeningIfMissing: true,
          tx: tx,
        ),
        throwsA(isA<InvalidAmountFailure>()),
      );
      await expectLater(
        recordSale(
          saleId: 42,
          amount: const Money(1000),
          description: 'بيع',
          createdByUserId: 0,
          adoptZeroOpeningIfMissing: true,
          tx: tx,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      final entry = await recordSale(
        saleId: 42,
        amount: const Money(3500),
        description: '   ',
        createdByUserId: 2,
        adoptZeroOpeningIfMissing: true,
        tx: tx,
      );
      expect(entry.transactionType, CashTransactionType.sale);
      expect(entry.direction, CashDirection.inDirection);
      expect(entry.saleId, 42);
      expect(entry.description, 'مبيعات فاتورة #42');
      expect(await repo.hasOpeningBalance(), isTrue);
    });

    test('ReverseCashTransactionUseCase, ReverseSaleCashEntryUseCase, and GetCashLedgerUseCase validate arguments', () async {
      final reverseTx = ReverseCashTransactionUseCase(repo, clock);
      final reverseSale = ReverseSaleCashEntryUseCase(repo, clock);
      final getLedger = GetCashLedgerUseCase(repo);
      final tx = _FakeTx();

      await expectLater(
        reverseTx(transactionId: 0),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        reverseSale(saleId: 0, createdByUserId: 1, tx: tx),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        getLedger(limit: -1),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        getLedger(offset: -1),
        throwsA(isA<ValidationFailure>()),
      );

      final recordSale = RecordSaleCashEntryUseCase(repo, clock);
      await recordSale(
        saleId: 77,
        amount: const Money(2500),
        description: 'فاتورة #77',
        createdByUserId: 1,
        adoptZeroOpeningIfMissing: true,
        tx: tx,
      );

      final reversal = await reverseSale(
        saleId: 77,
        createdByUserId: 1,
        reason: '  إلغاء فاتورة  ',
        tx: tx,
      );
      expect(reversal.transactionType, CashTransactionType.correction);
      expect(reversal.direction, CashDirection.outDirection);
      expect(reversal.amount, const Money(2500));
      expect(repo.lastReason, 'إلغاء فاتورة');
      expect(await repo.getCurrentBalance(), Money.zero);
    });

    test('PostCashExpenseBatchUseCase & PostBankDepositBatchUseCase validate items and post atomically', () async {
      await repo.postOpeningBalance(
        amount: const Money(10000),
        occurredAt: clock.now(),
      );
      final expenseBatch = PostCashExpenseBatchUseCase(repo, clock);
      final depositBatch = PostBankDepositBatchUseCase(repo, clock);

      expect(
        () => expenseBatch(items: const []),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => expenseBatch(
          items: const <CashOutflowBatchItemInput>[
            CashOutflowBatchItemInput(amount: Money(500), description: ' '),
          ],
        ),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => depositBatch(
          items: const <CashOutflowBatchItemInput>[
            CashOutflowBatchItemInput(amount: Money.zero),
          ],
        ),
        throwsA(isA<InvalidAmountFailure>()),
      );

      final createdExpenses = await expenseBatch(
        items: const <CashOutflowBatchItemInput>[
          CashOutflowBatchItemInput(
            amount: Money(1500),
            description: ' كهرباء ',
          ),
          CashOutflowBatchItemInput(amount: Money(2000), description: ' ماء '),
        ],
      );
      expect(createdExpenses, hasLength(2));
      expect(await repo.getCurrentBalance(), const Money(6500));

      final createdDeposits = await depositBatch(
        items: const <CashOutflowBatchItemInput>[
          CashOutflowBatchItemInput(amount: Money(3000), description: null),
        ],
      );
      expect(createdDeposits, hasLength(1));
      expect(await repo.getCurrentBalance(), const Money(3500));
    });

    test('GetCashTransactionDetailsUseCase & UpdateCashTransactionUseCase validate IDs/amounts', () async {
      final getDetails = GetCashTransactionDetailsUseCase(repo);
      final updateTx = UpdateCashTransactionUseCase(repo);

      expect(() => getDetails(0), throwsA(isA<NotFoundFailure>()));
      expect(
        () => updateTx(
          transactionId: 0,
          amount: const Money(1000),
          occurredAt: clock.now(),
        ),
        throwsA(isA<NotFoundFailure>()),
      );
      expect(
        () => updateTx(
          transactionId: 1,
          amount: const Money(-1),
          occurredAt: clock.now(),
        ),
        throwsA(isA<InvalidAmountFailure>()),
      );

      final opened = await repo.postOpeningBalance(
        amount: const Money(5000),
        occurredAt: clock.now(),
      );
      final loaded = await getDetails(opened.id);
      expect(loaded?.id, opened.id);

      final updated = await updateTx(
        transactionId: opened.id,
        amount: const Money(8000),
        occurredAt: clock.now(),
        description: '  معدل  ',
      );
      expect(updated.amount, const Money(8000));
      expect(updated.description, 'معدل');
    });
  });
}
