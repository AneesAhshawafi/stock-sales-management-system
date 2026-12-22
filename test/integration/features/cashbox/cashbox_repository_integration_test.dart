import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_outflow_batch_item_input.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

class _TestRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TestRootDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

Uint8List _makeJpeg({int r = 20, int g = 90, int b = 200}) {
  final image = img.Image(width: 24, height: 24, numChannels: 3);
  for (final pixel in image) {
    pixel
      ..r = r
      ..g = g
      ..b = b;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

List<File> _listPermanentDocuments(AppPaths paths) {
  final dir = Directory(paths.documentsDirectoryPath);
  if (!dir.existsSync()) return const <File>[];
  return dir.listSync(recursive: true).whereType<File>().toList();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory rootDir;
  late Directory tempDir;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('cashbox_int_root_');
    tempDir = Directory.systemTemp.createTempSync('cashbox_int_tmp_');
  });

  tearDown(() async {
    for (final dir in <Directory>[rootDir, tempDir]) {
      if (!dir.existsSync()) continue;
      for (var attempt = 0; attempt < 20; attempt++) {
        try {
          dir.deleteSync(recursive: true);
          break;
        } on FileSystemException {
          if (attempt == 19) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }
    }
  });

  ProviderContainer createContainer({DateTime? fixedNow}) {
    return ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TestRootDirectoryProvider(rootDir),
        ),
        documentTempDirectoryProvider.overrideWithValue(
          FixedTempDirectoryProvider(tempDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        clockProvider.overrideWithValue(
          _FixedClock(fixedNow ?? DateTime(2026, 12, 4, 12, 0)),
        ),
      ],
    );
  }

  Future<int> insertSaleRow(
    AppDatabase appDb, {
    required String invoiceNumber,
    required int totalMinor,
    String occurredAtIso = '2026-12-04T12:00:00.000',
    int createdBy = 1,
  }) async {
    final db = await appDb.database;
    return db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': invoiceNumber,
      'occurred_at': occurredAtIso,
      'created_by': createdBy,
      'status': 'posted',
      'total_minor': totalMinor,
      'created_at': occurredAtIso,
    });
  }

  group('Cashbox SQLite FFI integration', () {
    test(
      'enforces single cashbox opening balance and zero-adoption flow',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);

        final appDb = await container.read(appDatabaseProvider.future);
        final txRunner = await container.read(transactionRunnerProvider.future);
        final hasOpening = await container.read(
          hasCashOpeningBalanceUseCaseProvider.future,
        );
        final postOpening = await container.read(
          postCashOpeningBalanceUseCaseProvider.future,
        );
        final postExpense = await container.read(
          postCashExpenseUseCaseProvider.future,
        );
        final recordSale = await container.read(
          recordSaleCashEntryUseCaseProvider.future,
        );
        final getBalance = await container.read(
          getCurrentCashBalanceUseCaseProvider.future,
        );
        final getLedger = await container.read(
          getCashLedgerUseCaseProvider.future,
        );

        expect(await hasOpening(), isFalse);
        expect(await getBalance(), Money.zero);

        // Expense before opening requires zero-opening confirmation.
        await expectLater(
          postExpense(amount: const Money(500), description: 'مصاريف'),
          throwsA(
            isA<ZeroOpeningConfirmationRequiredFailure>().having(
              (e) => e.target,
              'target',
              OpeningBalanceTarget.cashbox,
            ),
          ),
        );

        // Adopting zero opening for an expense on empty cashbox still fails on
        // insufficient cash and rolls back the zero-opening completely.
        await expectLater(
          postExpense(
            amount: const Money(500),
            description: 'مصاريف',
            adoptZeroOpeningIfMissing: true,
          ),
          throwsA(
            isA<InsufficientCashFailure>().having(
              (e) => e.message,
              'message',
              'المبلغ أكبر من رصيد الخزنة.',
            ),
          ),
        );
        expect(await hasOpening(), isFalse);

        // Sale before opening requires confirmation, then succeeds with zero adoption.
        final saleId = await insertSaleRow(
          appDb,
          invoiceNumber: 'INV-20261204-0001',
          totalMinor: 7500,
        );
        await expectLater(
          txRunner.runInTransaction(
            (tx) => recordSale(
              saleId: saleId,
              amount: const Money(7500),
              description: 'فاتورة #1',
              createdByUserId: 1,
              adoptZeroOpeningIfMissing: false,
              tx: tx,
            ),
          ),
          throwsA(isA<ZeroOpeningConfirmationRequiredFailure>()),
        );
        expect(await hasOpening(), isFalse);

        await txRunner.runInTransaction(
          (tx) => recordSale(
            saleId: saleId,
            amount: const Money(7500),
            description: 'فاتورة #1',
            createdByUserId: 1,
            adoptZeroOpeningIfMissing: true,
            tx: tx,
          ),
        );

        expect(await hasOpening(), isTrue);
        expect(await getBalance(), const Money(7500));

        // Retroactive opening balance must now be rejected.
        await expectLater(
          postOpening(amount: const Money(1000)),
          throwsA(
            isA<DuplicateOpeningBalanceFailure>().having(
              (e) => e.target,
              'target',
              OpeningBalanceTarget.cashbox,
            ),
          ),
        );

        final ledger = await getLedger();
        expect(ledger, hasLength(2));
        // Newest-first display order (occurred_at DESC, id DESC).
        expect(ledger[0].transactionType, CashTransactionType.sale);
        expect(ledger[0].amount, const Money(7500));
        expect(ledger[1].transactionType, CashTransactionType.opening);
        expect(ledger[1].amount, Money.zero);
      },
    );

    test(
      'rejects expense and bank deposit exceeding balance with exact message',
      () async {
        final container = createContainer();
        addTearDown(container.dispose);

        final postOpening = await container.read(
          postCashOpeningBalanceUseCaseProvider.future,
        );
        final postExpense = await container.read(
          postCashExpenseUseCaseProvider.future,
        );
        final postDeposit = await container.read(
          postBankDepositUseCaseProvider.future,
        );
        final getBalance = await container.read(
          getCurrentCashBalanceUseCaseProvider.future,
        );

        await postOpening(amount: const Money(10000));

        await expectLater(
          postExpense(amount: const Money(10001), description: 'إيجار'),
          throwsA(
            isA<InsufficientCashFailure>().having(
              (e) => e.message,
              'message',
              'المبلغ أكبر من رصيد الخزنة.',
            ),
          ),
        );
        await expectLater(
          postDeposit(amount: const Money(10001), description: 'إيداع'),
          throwsA(
            isA<InsufficientCashFailure>().having(
              (e) => e.message,
              'message',
              'المبلغ أكبر من رصيد الخزنة.',
            ),
          ),
        );
        expect(await getBalance(), const Money(10000));

        await postExpense(amount: const Money(4000), description: 'إيجار');
        await postDeposit(amount: const Money(6000), description: 'إيداع بنكي');
        expect(await getBalance(), Money.zero);
      },
    );

    test('orders deterministically by (occurred_at, id) and recomputes exact running balances for backdated entries', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final appDb = await container.read(appDatabaseProvider.future);
      final txRunner = await container.read(transactionRunnerProvider.future);
      final postOpening = await container.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      final postExpense = await container.read(
        postCashExpenseUseCaseProvider.future,
      );
      final postDeposit = await container.read(
        postBankDepositUseCaseProvider.future,
      );
      final recordSale = await container.read(
        recordSaleCashEntryUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getCashLedgerUseCaseProvider.future,
      );

      final sameTimestamp = DateTime(2026, 12, 4, 9, 0);
      final t12 = DateTime(2026, 12, 4, 12, 0);
      final t14 = DateTime(2026, 12, 4, 14, 0);
      final t10Backdated = DateTime(2026, 12, 4, 10, 0);

      // Two entries at exact same timestamp break ties by id ASC.
      final opening = await postOpening(
        amount: const Money(10000),
        occurredAt: sameTimestamp,
      );
      final sameTimeExpense = await postExpense(
        amount: const Money(1000),
        occurredAt: sameTimestamp,
        description: 'مصروف بنفس التوقيت',
      );
      expect(sameTimeExpense.id, greaterThan(opening.id));

      // Later entries on the same day.
      final noonExpense = await postExpense(
        amount: const Money(3000),
        occurredAt: t12,
        description: 'مصروف الظهر',
      );
      final saleId = await insertSaleRow(
        appDb,
        invoiceNumber: 'INV-20261204-0002',
        totalMinor: 5000,
        occurredAtIso: '2026-12-04T14:00:00.000',
      );
      final saleEntry = await txRunner.runInTransaction(
        (tx) => recordSale(
          saleId: saleId,
          amount: const Money(5000),
          occurredAt: t14,
          description: 'فاتورة #2',
          createdByUserId: 1,
          adoptZeroOpeningIfMissing: false,
          tx: tx,
        ),
      );

      // Backdated deposit at 10:00 that keeps balance valid at every step.
      final backdatedDeposit = await postDeposit(
        amount: const Money(2000),
        occurredAt: t10Backdated,
        description: 'إيداع بأثر رجعي',
      );
      expect(backdatedDeposit.balanceBefore, const Money(9000));
      expect(backdatedDeposit.balanceAfter, const Money(7000));

      // Backdated expense at 10:00 that would make 12:00 go negative (7000 - 4500 - 3000 < 0)
      // must be rejected even though total current balance is 9000!
      await expectLater(
        postExpense(
          amount: const Money(4500),
          occurredAt: t10Backdated,
          description: 'مصروف سيكسر رصيد الظهر',
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );

      final ledger = await getLedger();
      // Returned newest-first (occurred_at DESC, id DESC) while preserving exact
      // chronological balanceBefore / balanceAfter computed in ASC order.
      expect(ledger.map((e) => e.id).toList(), <int>[
        saleEntry.id,
        noonExpense.id,
        backdatedDeposit.id,
        sameTimeExpense.id,
        opening.id,
      ]);

      expect(ledger[0].balanceBefore, const Money(4000));
      expect(ledger[0].balanceAfter, const Money(9000));

      expect(ledger[1].balanceBefore, const Money(7000));
      expect(ledger[1].balanceAfter, const Money(4000));

      expect(ledger[2].balanceBefore, const Money(9000));
      expect(ledger[2].balanceAfter, const Money(7000));

      expect(ledger[3].balanceBefore, const Money(10000));
      expect(ledger[3].balanceAfter, const Money(9000));

      expect(ledger[4].balanceBefore, Money.zero);
      expect(ledger[4].balanceAfter, const Money(10000));

      // Filtered query by type still preserves exact chronological before/after
      // and orders newest-first!
      final expensesOnly = await getLedger(type: CashTransactionType.expense);
      expect(expensesOnly, hasLength(2));
      expect(expensesOnly[0].balanceBefore, const Money(7000));
      expect(expensesOnly[0].balanceAfter, const Money(4000));
      expect(expensesOnly[1].balanceBefore, const Money(10000));
      expect(expensesOnly[1].balanceAfter, const Money(9000));
    });

    test('commits bank deposit slip inside transaction and rolls back safely on failure', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final paths = await container.read(appPathsProvider.future);
      final postOpening = await container.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      final postDeposit = await container.read(
        postBankDepositUseCaseProvider.future,
      );
      final stageDoc = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getCurrentCashBalanceUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getCashLedgerUseCaseProvider.future,
      );

      await postOpening(amount: const Money(25000));

      // 1. Rollback safety when cash is insufficient: no permanent file or DB row.
      final stagedForFailedCash = await stageDoc(
        bytes: _makeJpeg(r: 210, g: 40, b: 40),
        documentType: DocumentType.bankDepositSlip,
        originalFileName: 'too_high.jpg',
      );
      await expectLater(
        postDeposit(
          amount: const Money(30000),
          description: 'إيداع مرفوض',
          documentDraft: stagedForFailedCash,
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );
      expect(_listPermanentDocuments(paths), isEmpty);
      expect(await getBalance(), const Money(25000));

      // 2. Rollback safety when staged document draft is missing/invalid:
      // cash transaction insert must roll back so balance remains 25000.
      const missingDraft = PendingDocumentDraft(
        tempFilePath: '/nonexistent/missing_slip.jpg',
        documentType: DocumentType.bankDepositSlip,
        originalFileName: 'missing_slip.jpg',
      );
      await expectLater(
        postDeposit(
          amount: const Money(5000),
          description: 'إيداع بمستند مفقود',
          documentDraft: missingDraft,
        ),
        throwsA(isA<DocumentStorageFailure>()),
      );
      expect(await getBalance(), const Money(25000));
      expect(await getLedger(), hasLength(1));

      // 3. Valid bank deposit with staged slip commits atomically.
      final validDraft = await stageDoc(
        bytes: _makeJpeg(r: 30, g: 180, b: 90),
        documentType: DocumentType.bankDepositSlip,
        originalFileName: 'deposit_slip.jpg',
      );
      final posted = await postDeposit(
        amount: const Money(15000),
        description: 'إيداع بنكي معتمد',
        documentDraft: validDraft,
      );

      expect(posted.attachment, isNotNull);
      expect(posted.attachment!.sourceType, DocumentSourceType.cashTransaction);
      expect(posted.attachment!.sourceId, posted.id);
      expect(posted.attachment!.documentType, DocumentType.bankDepositSlip);
      expect(posted.attachment!.relativePath, startsWith('documents/2026/12/'));
      expect(p.isAbsolute(posted.attachment!.relativePath), isFalse);
      expect(_listPermanentDocuments(paths), hasLength(1));
      expect(File(validDraft.tempFilePath).existsSync(), isFalse);
      expect(await getBalance(), const Money(10000));

      final ledger = await getLedger();
      expect(ledger[0].attachment, equals(posted.attachment));
    });

    test('validates reversals against negative balance, updates status without deleting, and uses active_user_id', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final appDb = await container.read(appDatabaseProvider.future);
      final txRunner = await container.read(transactionRunnerProvider.future);
      final db = await appDb.database;

      // Add second local operator and switch active_user_id = '2'.
      final secondUserId = await db.insert(DbTables.users, <String, Object?>{
        'display_name': 'سارة أحمد',
        'is_active': 1,
      });
      await db.update(
        DbTables.appSettings,
        <String, Object?>{'value': secondUserId.toString()},
        where: 'key = ?',
        whereArgs: const <Object?>[AppSettingKeys.activeUserId],
      );

      final postOpening = await container.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      final postExpense = await container.read(
        postCashExpenseUseCaseProvider.future,
      );
      final recordSale = await container.read(
        recordSaleCashEntryUseCaseProvider.future,
      );
      final reverseTx = await container.read(
        reverseCashTransactionUseCaseProvider.future,
      );
      final reverseSale = await container.read(
        reverseSaleCashEntryUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getCurrentCashBalanceUseCaseProvider.future,
      );
      final getLedger = await container.read(
        getCashLedgerUseCaseProvider.future,
      );

      final opening = await postOpening(
        amount: const Money(10000),
        occurredAt: DateTime(2026, 12, 4, 8, 0),
      );
      expect(opening.createdByUserId, secondUserId);
      expect(opening.createdByDisplayName, 'سارة أحمد');

      final expense = await postExpense(
        amount: const Money(4000),
        occurredAt: DateTime(2026, 12, 4, 9, 0),
        description: 'قرطاسية',
      );
      expect(await getBalance(), const Money(6000));

      // Reversing opening (10,000) when current balance is 6,000 would drive
      // cashbox negative -> must reject with InsufficientCashFailure!
      await expectLater(
        reverseTx(
          transactionId: opening.id,
          occurredAt: DateTime(2026, 12, 4, 10, 0),
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );
      expect(await getBalance(), const Money(6000));

      // Reverse the expense -> restores balance to 10,000 without deleting.
      final expenseCorrection = await reverseTx(
        transactionId: expense.id,
        occurredAt: DateTime(2026, 12, 4, 10, 30),
        reason: 'خطأ في المبلغ',
      );
      expect(expenseCorrection.transactionType, CashTransactionType.correction);
      expect(expenseCorrection.direction, CashDirection.inDirection);
      expect(expenseCorrection.reversedId, expense.id);
      expect(expenseCorrection.amount, const Money(4000));
      expect(await getBalance(), const Money(10000));

      // Second reversal of same transaction rejected.
      await expectLater(
        reverseTx(
          transactionId: expense.id,
          occurredAt: DateTime(2026, 12, 4, 10, 35),
        ),
        throwsA(isA<AlreadyReversedFailure>()),
      );

      // Reversing a correction rejected.
      await expectLater(
        reverseTx(
          transactionId: expenseCorrection.id,
          occurredAt: DateTime(2026, 12, 4, 10, 40),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Post sale and reverse it via reverseSaleCashEntry inside tx.
      final saleId = await insertSaleRow(
        appDb,
        invoiceNumber: 'INV-20261204-0003',
        totalMinor: 3500,
        occurredAtIso: '2026-12-04T11:00:00.000',
        createdBy: secondUserId,
      );
      await txRunner.runInTransaction(
        (tx) => recordSale(
          saleId: saleId,
          amount: const Money(3500),
          occurredAt: DateTime(2026, 12, 4, 11, 0),
          description: 'فاتورة #3',
          createdByUserId: secondUserId,
          adoptZeroOpeningIfMissing: false,
          tx: tx,
        ),
      );
      expect(await getBalance(), const Money(13500));

      final saleReversal = await txRunner.runInTransaction(
        (tx) => reverseSale(
          saleId: saleId,
          occurredAt: DateTime(2026, 12, 4, 11, 30),
          reason: 'مرتجع فاتورة',
          createdByUserId: secondUserId,
          tx: tx,
        ),
      );
      expect(saleReversal.saleId, isNull);
      expect(saleReversal.direction, CashDirection.outDirection);
      expect(await getBalance(), const Money(10000));

      final ledger = await getLedger();
      expect(ledger, hasLength(5));
      expect(ledger[1].status, CashTransactionStatus.reversed);
      expect(ledger[3].status, CashTransactionStatus.reversed);
    });

    test('supports atomic batch expenses/deposits, multi-attachments, details screen query, and chronological edit with rollback', () async {
      final container = createContainer();
      addTearDown(() async {
        container.dispose();
        await Future<void>.delayed(Duration.zero);
      });

      final paths = await container.read(appPathsProvider.future);
      final postOpening = await container.read(
        postCashOpeningBalanceUseCaseProvider.future,
      );
      final postExpenseBatch = await container.read(
        postCashExpenseBatchUseCaseProvider.future,
      );
      final postDepositBatch = await container.read(
        postBankDepositBatchUseCaseProvider.future,
      );
      final getDetails = await container.read(
        getCashTransactionDetailsUseCaseProvider.future,
      );
      final updateCash = await container.read(
        updateCashTransactionUseCaseProvider.future,
      );
      final getBalance = await container.read(
        getCurrentCashBalanceUseCaseProvider.future,
      );
      final stageDoc = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );

      final opening = await postOpening(
        amount: const Money(10000),
        occurredAt: DateTime(2026, 12, 4, 8, 0),
        description: 'افتتاحي',
      );

      // Atomic batch failure rollback: total (6000 + 5000 = 11000) > 10000 -> NOTHING committed!
      final badDraft = await stageDoc(
        bytes: _makeJpeg(r: 100),
        documentType: DocumentType.expenseReceipt,
        originalFileName: 'bad_exp.jpg',
      );
      await expectLater(
        postExpenseBatch(
          occurredAt: DateTime(2026, 12, 4, 9, 0),
          items: <CashOutflowBatchItemInput>[
            CashOutflowBatchItemInput(
              amount: const Money(6000),
              description: 'مصروف 1',
              documentDrafts: <PendingDocumentDraft>[badDraft],
            ),
            const CashOutflowBatchItemInput(
              amount: Money(5000),
              description: 'مصروف يتجاوز الرصيد',
            ),
          ],
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );
      expect(await getBalance(), const Money(10000));
      expect(_listPermanentDocuments(paths), isEmpty);

      // Valid batch with 2 expenses and independent multi-attachments.
      final doc1 = await stageDoc(
        bytes: _makeJpeg(r: 40),
        documentType: DocumentType.expenseReceipt,
        originalFileName: 'e1_a.jpg',
      );
      final doc2 = await stageDoc(
        bytes: _makeJpeg(r: 60),
        documentType: DocumentType.expenseReceipt,
        originalFileName: 'e1_b.jpg',
      );
      final doc3 = await stageDoc(
        bytes: _makeJpeg(r: 80),
        documentType: DocumentType.expenseReceipt,
        originalFileName: 'e2_a.jpg',
      );
      final batch = await postExpenseBatch(
        occurredAt: DateTime(2026, 12, 4, 9, 30),
        items: <CashOutflowBatchItemInput>[
          CashOutflowBatchItemInput(
            amount: const Money(2500),
            description: 'كهرباء',
            documentDrafts: <PendingDocumentDraft>[doc1, doc2],
          ),
          CashOutflowBatchItemInput(
            amount: const Money(1500),
            description: 'مياه',
            documentDrafts: <PendingDocumentDraft>[doc3],
          ),
        ],
      );
      expect(batch, hasLength(2));
      expect(await getBalance(), const Money(6000));
      expect(_listPermanentDocuments(paths), hasLength(3));

      final exp1Details = await getDetails(batch.first.id);
      expect(exp1Details!.effectiveAttachments, hasLength(2));
      expect(exp1Details.balanceBefore, const Money(10000));
      expect(exp1Details.balanceAfter, const Money(7500));

      // Bank deposit batch leaves 1000 remaining.
      await postDepositBatch(
        occurredAt: DateTime(2026, 12, 4, 10, 0),
        items: const <CashOutflowBatchItemInput>[
          CashOutflowBatchItemInput(
            amount: Money(3000),
            description: 'إيداع 1',
          ),
          CashOutflowBatchItemInput(
            amount: Money(2000),
            description: 'إيداع 2',
          ),
        ],
      );
      expect(await getBalance(), const Money(1000));

      // Direct edit that would drive timeline negative rolls back cleanly!
      // Reducing opening from 10000 to 8000 drives later deposits below 0 (-1000).
      await expectLater(
        updateCash(
          transactionId: opening.id,
          amount: const Money(8000),
          occurredAt: DateTime(2026, 12, 4, 8, 0),
          description: 'افتتاحي معدل مرفوض',
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );
      // Moving expense #1 earlier to 07:00 (before opening at 08:00!) also fails chronologically!
      await expectLater(
        updateCash(
          transactionId: batch.first.id,
          amount: const Money(2500),
          occurredAt: DateTime(2026, 12, 4, 7, 0),
          description: 'كهرباء قبل الافتتاحي',
        ),
        throwsA(isA<InsufficientCashFailure>()),
      );
      expect(await getBalance(), const Money(1000));

      // Valid edit: change expense #1 from 2500 to 2000, remove 1 photo, add 1 photo.
      final doc4 = await stageDoc(
        bytes: _makeJpeg(r: 90),
        documentType: DocumentType.expenseReceipt,
        originalFileName: 'e1_c.jpg',
      );
      final removedDocId = exp1Details.effectiveAttachments.first.id;
      final edited = await updateCash(
        transactionId: batch.first.id,
        amount: const Money(2000),
        occurredAt: DateTime(2026, 12, 4, 9, 30),
        description: 'كهرباء معدلة',
        addedDocuments: <PendingDocumentDraft>[doc4],
        removedDocumentIds: <int>[removedDocId],
      );
      expect(edited.amount, const Money(2000));
      expect(edited.description, 'كهرباء معدلة');
      expect(edited.effectiveAttachments, hasLength(2));
      expect(
        edited.effectiveAttachments.any(
          (d) => d.originalFileName == 'e1_c.jpg',
        ),
        isTrue,
      );
      expect(await getBalance(), const Money(1500));
      expect(_listPermanentDocuments(paths), hasLength(3));
    });
  });
}
