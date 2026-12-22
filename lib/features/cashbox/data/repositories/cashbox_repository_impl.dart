import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';

import '../../domain/entities/cash_direction.dart';
import '../../domain/entities/cash_ledger_entry.dart';
import '../../domain/entities/cash_outflow_batch_item_input.dart';
import '../../domain/entities/cash_transaction_status.dart';
import '../../domain/entities/cash_transaction_type.dart';
import '../../domain/entities/cashbox_validation_messages.dart';
import '../../domain/repositories/cashbox_repository.dart';
import '../datasources/cashbox_dao.dart';

/// SQLite-backed implementation of [CashboxRepository].
class CashboxRepositoryImpl implements CashboxRepository {
  const CashboxRepositoryImpl({
    required this._dao,
    required this._transactionRunner,
    required this._commitPendingDocumentUseCase,
    this._documentsRepository,
    this._clock = const SystemClock(),
  });

  final CashboxDao _dao;
  final TransactionRunner _transactionRunner;
  final CommitPendingDocumentUseCase _commitPendingDocumentUseCase;
  final DocumentsRepository? _documentsRepository;
  final Clock _clock;

  Future<T> _runInTx<T>(
    TransactionContext? tx,
    Future<T> Function(TransactionContext innerTx) action,
  ) {
    if (tx != null) {
      return action(tx);
    }
    return _transactionRunner.runInTransaction(action);
  }

  @override
  Future<int> getActiveUserId({TransactionContext? tx}) {
    return _dao.getActiveUserId(tx: tx);
  }

  @override
  Future<Money> getCurrentBalance({TransactionContext? tx}) async {
    final balanceMinor = await _dao.queryCurrentBalanceMinor(tx: tx);
    return Money(balanceMinor);
  }

  @override
  Future<bool> hasOpeningBalance({TransactionContext? tx}) {
    return _dao.hasOpeningBalance(tx: tx);
  }

  @override
  Future<CashLedgerEntry> postOpeningBalance({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (!amount.isNonNegative) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBeNonNegative,
      );
    }
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    return _runInTx(tx, (innerTx) async {
      if (await _dao.hasOpeningBalance(tx: innerTx)) {
        throw const DuplicateOpeningBalanceFailure(
          target: OpeningBalanceTarget.cashbox,
        );
      }

      final user = await _resolveAndVerifyUser(createdByUserId, innerTx);
      final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
      final createdAt = _clock.now();
      final createdAtIso = IsoDate.formatTimestamp(createdAt);
      final trimmedDesc = _normalizeOptionalText(description);

      final balances = await _computeInsertionBalancesAndValidate(
        direction: CashDirection.inDirection,
        amount: amount,
        occurredAtIso: occurredAtIso,
        tx: innerTx,
      );

      final int insertedId;
      try {
        insertedId = await _dao.insertTransaction(
          transactionTypeDbValue: CashTransactionType.opening.dbValue,
          directionDbValue: CashDirection.inDirection.dbValue,
          occurredAtIso: occurredAtIso,
          amountMinor: amount.minorAmount,
          description: trimmedDesc,
          saleId: null,
          reversedId: null,
          balanceBeforeMinor: balances.balanceBefore.minorAmount,
          balanceAfterMinor: balances.balanceAfter.minorAmount,
          createdByUserId: user.id,
          statusDbValue: CashTransactionStatus.posted.dbValue,
          createdAtIso: createdAtIso,
          tx: innerTx,
        );
      } on DatabaseException catch (error) {
        throw _translateDbException(error);
      }

      return _buildEntryFromInserted(
        id: insertedId,
        transactionType: CashTransactionType.opening,
        direction: CashDirection.inDirection,
        occurredAt: IsoDate.parseTimestamp(occurredAtIso),
        amount: amount,
        description: trimmedDesc,
        saleId: null,
        reversedId: null,
        balanceBefore: balances.balanceBefore,
        balanceAfter: balances.balanceAfter,
        createdByUserId: user.id,
        createdByDisplayName: user.displayName,
        status: CashTransactionStatus.posted,
        createdAt: IsoDate.parseTimestamp(createdAtIso),
      );
    });
  }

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
  }) {
    if (!amount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }
    final trimmedDescription = description.trim();
    if (trimmedDescription.isEmpty) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.emptyExpenseDescription,
        code: 'empty_expense_description',
      );
    }

    return _postOutflow(
      transactionType: CashTransactionType.expense,
      amount: amount,
      occurredAt: occurredAt,
      description: trimmedDescription,
      documentDrafts: _mergeDrafts(
        single: documentDraft,
        multiple: documentDrafts,
      ),
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }

  @override
  Future<List<CashLedgerEntry>> postExpenseBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (items.isEmpty) {
      throw const ValidationFailure(
        message: 'أضف عملية مصروف واحدة على الأقل.',
        code: 'empty_cash_batch',
      );
    }
    final normalized = <CashOutflowBatchItemInput>[];
    for (final item in items) {
      if (!item.amount.isPositive) {
        throw const InvalidAmountFailure(
          message: AppErrorMessages.amountMustBePositive,
        );
      }
      final trimmedDesc = item.description?.trim() ?? '';
      if (trimmedDesc.isEmpty) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.emptyExpenseDescription,
          code: 'empty_expense_description',
        );
      }
      normalized.add(
        CashOutflowBatchItemInput(
          amount: item.amount,
          description: trimmedDesc,
          documentDrafts: item.documentDrafts,
        ),
      );
    }

    return _postOutflowBatch(
      transactionType: CashTransactionType.expense,
      items: normalized,
      occurredAt: occurredAt,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: createdByUserId,
      tx: tx,
    );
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
  }) {
    if (!amount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }

    return _postOutflow(
      transactionType: CashTransactionType.bankDeposit,
      amount: amount,
      occurredAt: occurredAt,
      description: _normalizeOptionalText(description),
      documentDrafts: _mergeDrafts(
        single: documentDraft,
        multiple: documentDrafts,
      ),
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }

  @override
  Future<List<CashLedgerEntry>> postBankDepositBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (items.isEmpty) {
      throw const ValidationFailure(
        message: 'أضف عملية إيداع واحدة على الأقل.',
        code: 'empty_cash_batch',
      );
    }
    final normalized = <CashOutflowBatchItemInput>[];
    for (final item in items) {
      if (!item.amount.isPositive) {
        throw const InvalidAmountFailure(
          message: AppErrorMessages.amountMustBePositive,
        );
      }
      normalized.add(
        CashOutflowBatchItemInput(
          amount: item.amount,
          description: _normalizeOptionalText(item.description),
          documentDrafts: item.documentDrafts,
        ),
      );
    }

    return _postOutflowBatch(
      transactionType: CashTransactionType.bankDeposit,
      items: normalized,
      occurredAt: occurredAt,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: createdByUserId,
      tx: tx,
    );
  }

  Future<CashLedgerEntry> _postOutflow({
    required CashTransactionType transactionType,
    required Money amount,
    required DateTime occurredAt,
    required String? description,
    required List<PendingDocumentDraft> documentDrafts,
    required bool adoptZeroOpeningIfMissing,
    required int? createdByUserId,
    required TransactionContext? tx,
  }) async {
    final results = await _postOutflowBatch(
      transactionType: transactionType,
      items: <CashOutflowBatchItemInput>[
        CashOutflowBatchItemInput(
          amount: amount,
          description: description,
          documentDrafts: documentDrafts,
        ),
      ],
      occurredAt: occurredAt,
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      createdByUserId: createdByUserId,
      tx: tx,
    );
    return results.single;
  }

  Future<List<CashLedgerEntry>> _postOutflowBatch({
    required CashTransactionType transactionType,
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    required int? createdByUserId,
    required TransactionContext? tx,
  }) {
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    return _runInTx(tx, (innerTx) async {
      final user = await _resolveAndVerifyUser(createdByUserId, innerTx);
      final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
      final createdAt = _clock.now();
      final createdAtIso = IsoDate.formatTimestamp(createdAt);

      await _ensureOpeningOrAdoptZero(
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        occurredAtIso: occurredAtIso,
        createdAtIso: createdAtIso,
        userId: user.id,
        tx: innerTx,
      );

      final createdEntries = <CashLedgerEntry>[];
      final writtenPaths = <String>[];
      try {
        for (final item in items) {
          final balances = await _computeInsertionBalancesAndValidate(
            direction: CashDirection.outDirection,
            amount: item.amount,
            occurredAtIso: occurredAtIso,
            tx: innerTx,
          );

          final int insertedId;
          try {
            insertedId = await _dao.insertTransaction(
              transactionTypeDbValue: transactionType.dbValue,
              directionDbValue: CashDirection.outDirection.dbValue,
              occurredAtIso: occurredAtIso,
              amountMinor: item.amount.minorAmount,
              description: item.description,
              saleId: null,
              reversedId: null,
              balanceBeforeMinor: balances.balanceBefore.minorAmount,
              balanceAfterMinor: balances.balanceAfter.minorAmount,
              createdByUserId: user.id,
              statusDbValue: CashTransactionStatus.posted.dbValue,
              createdAtIso: createdAtIso,
              tx: innerTx,
            );
          } on DatabaseException catch (error) {
            throw _translateDbException(error);
          }

          final attachments = await _commitDocumentDrafts(
            sourceId: insertedId,
            drafts: item.documentDrafts,
            tx: innerTx,
          );
          for (final doc in attachments) {
            writtenPaths.add(doc.relativePath);
          }

          createdEntries.add(
            _buildEntryFromInserted(
              id: insertedId,
              transactionType: transactionType,
              direction: CashDirection.outDirection,
              occurredAt: IsoDate.parseTimestamp(occurredAtIso),
              amount: item.amount,
              description: item.description,
              saleId: null,
              reversedId: null,
              balanceBefore: balances.balanceBefore,
              balanceAfter: balances.balanceAfter,
              createdByUserId: user.id,
              createdByDisplayName: user.displayName,
              status: CashTransactionStatus.posted,
              createdAt: IsoDate.parseTimestamp(createdAtIso),
              attachment: attachments.isEmpty ? null : attachments.first,
              attachments: attachments,
            ),
          );
        }
      } catch (_) {
        if (writtenPaths.isNotEmpty && _documentsRepository != null) {
          await _documentsRepository.cleanupCommittedFiles(writtenPaths);
        }
        rethrow;
      }

      return createdEntries;
    });
  }

  @override
  Future<CashLedgerEntry?> getCashTransactionDetails(
    int transactionId, {
    TransactionContext? tx,
  }) async {
    if (transactionId <= 0) {
      throw const NotFoundFailure();
    }
    final row = await _dao.getRowById(transactionId, tx: tx);
    if (row == null) {
      return null;
    }

    final timeline = await _dao.queryPostedTimeline(tx: tx);
    var beforeMinor = row['balance_before_minor']! as int;
    var afterMinor = row['balance_after_minor']! as int;
    var runningMinor = 0;
    for (final item in timeline) {
      final itemId = item['id']! as int;
      final itemDir = CashDirection.fromDbValue(item['direction']! as String);
      final itemAmount = item['amount_minor']! as int;
      final itemBefore = runningMinor;
      final itemAfter =
          itemBefore +
          (itemDir == CashDirection.inDirection ? itemAmount : -itemAmount);
      runningMinor = itemAfter;
      if (itemId == transactionId) {
        beforeMinor = itemBefore;
        afterMinor = itemAfter;
        break;
      }
    }

    var entry = _mapRow(
      row,
      balanceBefore: Money(beforeMinor),
      balanceAfter: Money(afterMinor),
    );
    if (_documentsRepository != null) {
      final docs = await _documentsRepository.listBySource(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: transactionId,
        tx: tx,
      );
      entry = entry.copyWith(
        attachment: docs.isEmpty ? null : docs.first,
        clearAttachment: docs.isEmpty,
        attachments: docs,
      );
    } else if (entry.attachment != null) {
      entry = entry.copyWith(
        attachments: <DocumentAttachment>[entry.attachment!],
      );
    }
    return entry;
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
    if (transactionId <= 0) {
      throw const NotFoundFailure();
    }

    final result = await _runInTx(tx, (innerTx) async {
      final originalRow = await _dao.getRowById(transactionId, tx: innerTx);
      if (originalRow == null) {
        throw const NotFoundFailure();
      }
      final status = CashTransactionStatus.fromDbValue(
        originalRow['status']! as String,
      );
      if (status != CashTransactionStatus.posted) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل حركة معكوسة أو مسودة.',
          code: 'cannot_edit_non_posted_cash',
        );
      }
      final txType = CashTransactionType.fromDbValue(
        originalRow['transaction_type']! as String,
      );
      if (txType == CashTransactionType.correction ||
          txType == CashTransactionType.sale) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل قيود المبيعات أو التصحيح مباشرة.',
          code: 'cannot_edit_cash_type',
        );
      }

      if (txType == CashTransactionType.opening) {
        if (!amount.isNonNegative) {
          throw const InvalidAmountFailure(
            message: AppErrorMessages.amountMustBeNonNegative,
          );
        }
      } else {
        if (!amount.isPositive) {
          throw const InvalidAmountFailure(
            message: AppErrorMessages.amountMustBePositive,
          );
        }
      }

      final normalizedDesc = _normalizeOptionalText(description);
      if (txType == CashTransactionType.expense && normalizedDesc == null) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.emptyExpenseDescription,
          code: 'empty_expense_description',
        );
      }

      final originalDirection = CashDirection.fromDbValue(
        originalRow['direction']! as String,
      );

      await _simulateAndUpdateTransactionRecordInTx(
        transactionId: transactionId,
        originalDirection: originalDirection,
        amount: amount,
        occurredAt: occurredAt,
        description: normalizedDesc,
        tx: innerTx,
      );

      var deletedPaths = const <String>[];
      if (removedDocumentIds.isNotEmpty && _documentsRepository != null) {
        deletedPaths = await _documentsRepository.deleteByIdsForSource(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: transactionId,
          documentIds: removedDocumentIds,
          tx: innerTx,
        );
      }

      if (addedDocuments.isNotEmpty) {
        await _commitDocumentDrafts(
          sourceId: transactionId,
          drafts: addedDocuments,
          tx: innerTx,
        );
      }

      final updatedEntry = await getCashTransactionDetails(
        transactionId,
        tx: innerTx,
      );
      if (updatedEntry == null) {
        throw const NotFoundFailure();
      }
      return (entry: updatedEntry, deletedPaths: deletedPaths);
    });

    if (tx == null &&
        result.deletedPaths.isNotEmpty &&
        _documentsRepository != null) {
      await _documentsRepository.cleanupCommittedFiles(result.deletedPaths);
    }

    return result.entry;
  }

  @override
  Future<CashLedgerEntry> updateSaleCashEntry({
    required int saleId,
    required Money newAmount,
    required DateTime occurredAt,
    String? description,
    required TransactionContext tx,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    if (!newAmount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }

    final transactionId = await _dao.findTransactionIdBySaleId(saleId, tx: tx);
    if (transactionId == null) {
      throw const NotFoundFailure();
    }

    final originalRow = await _dao.getRowById(transactionId, tx: tx);
    if (originalRow == null) {
      throw const NotFoundFailure();
    }
    final status = CashTransactionStatus.fromDbValue(
      originalRow['status']! as String,
    );
    if (status != CashTransactionStatus.posted) {
      throw const ValidationFailure(
        message: 'لا يمكن تعديل قيد خزنة غير معتمد.',
        code: 'cannot_edit_non_posted_cash',
      );
    }

    final originalDirection = CashDirection.fromDbValue(
      originalRow['direction']! as String,
    );
    final normalizedDesc = _normalizeOptionalText(description);

    await _simulateAndUpdateTransactionRecordInTx(
      transactionId: transactionId,
      originalDirection: originalDirection,
      amount: newAmount,
      occurredAt: occurredAt,
      description: normalizedDesc,
      tx: tx,
    );

    final updated = await getCashTransactionDetails(transactionId, tx: tx);
    if (updated == null) {
      throw const NotFoundFailure();
    }
    return updated;
  }

  Future<void> _simulateAndUpdateTransactionRecordInTx({
    required int transactionId,
    required CashDirection originalDirection,
    required Money amount,
    required DateTime occurredAt,
    required String? description,
    required TransactionContext tx,
  }) async {
    final newOccurredAtIso = IsoDate.formatTimestamp(occurredAt);

    // Re-simulate the ENTIRE posted chronological timeline with the edited
    // transaction replaced in place.
    final timeline = await _dao.queryPostedTimeline(tx: tx);
    final simulated =
        <
          ({
            int id,
            String occurredAtIso,
            CashDirection direction,
            int amountMinor,
          })
        >[];
    for (final row in timeline) {
      final id = row['id']! as int;
      if (id == transactionId) {
        simulated.add((
          id: id,
          occurredAtIso: newOccurredAtIso,
          direction: originalDirection,
          amountMinor: amount.minorAmount,
        ));
      } else {
        simulated.add((
          id: id,
          occurredAtIso: row['occurred_at']! as String,
          direction: CashDirection.fromDbValue(row['direction']! as String),
          amountMinor: row['amount_minor']! as int,
        ));
      }
    }

    simulated.sort((a, b) {
      final cmp = a.occurredAtIso.compareTo(b.occurredAtIso);
      if (cmp != 0) return cmp;
      return a.id.compareTo(b.id);
    });

    var runningMinor = 0;
    var updatedBeforeMinor = 0;
    var updatedAfterMinor = 0;
    for (final item in simulated) {
      final beforeMinor = runningMinor;
      final signedDelta = item.direction == CashDirection.inDirection
          ? item.amountMinor
          : -item.amountMinor;
      final afterMinor = beforeMinor + signedDelta;
      runningMinor = afterMinor;
      if (item.id == transactionId) {
        updatedBeforeMinor = beforeMinor;
        updatedAfterMinor = afterMinor;
      }
      if (afterMinor < 0) {
        final safeAvailable = math.max(0, beforeMinor);
        final failingRequested = originalDirection == CashDirection.outDirection
            ? amount
            : Money(item.amountMinor);
        final failingOccurredAt =
            originalDirection == CashDirection.outDirection
            ? occurredAt
            : IsoDate.parseTimestamp(item.occurredAtIso);
        throw InsufficientCashFailure(
          availableBalance: Money(safeAvailable),
          requestedAmount: failingRequested,
          occurredAt: failingOccurredAt,
        );
      }
    }

    try {
      final updatedCount = await _dao.updateTransaction(
        id: transactionId,
        occurredAtIso: newOccurredAtIso,
        amountMinor: amount.minorAmount,
        description: description,
        balanceBeforeMinor: updatedBeforeMinor,
        balanceAfterMinor: updatedAfterMinor,
        tx: tx,
      );
      if (updatedCount != 1) {
        throw const ValidationFailure(
          message: 'لا يمكن تعديل حركة معكوسة أو مسودة.',
          code: 'cannot_edit_non_posted_cash',
        );
      }
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }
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
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    if (!amount.isPositive) {
      throw const InvalidAmountFailure(
        message: AppErrorMessages.amountMustBePositive,
      );
    }
    if (createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    final user = await _resolveAndVerifyUser(createdByUserId, tx);
    final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
    final createdAt = _clock.now();
    final createdAtIso = IsoDate.formatTimestamp(createdAt);
    final trimmedDesc = _normalizeOptionalText(description);

    await _ensureOpeningOrAdoptZero(
      adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
      occurredAtIso: occurredAtIso,
      createdAtIso: createdAtIso,
      userId: user.id,
      tx: tx,
    );

    final balances = await _computeInsertionBalancesAndValidate(
      direction: CashDirection.inDirection,
      amount: amount,
      occurredAtIso: occurredAtIso,
      tx: tx,
    );

    final int insertedId;
    try {
      insertedId = await _dao.insertTransaction(
        transactionTypeDbValue: CashTransactionType.sale.dbValue,
        directionDbValue: CashDirection.inDirection.dbValue,
        occurredAtIso: occurredAtIso,
        amountMinor: amount.minorAmount,
        description: trimmedDesc,
        saleId: saleId,
        reversedId: null,
        balanceBeforeMinor: balances.balanceBefore.minorAmount,
        balanceAfterMinor: balances.balanceAfter.minorAmount,
        createdByUserId: user.id,
        statusDbValue: CashTransactionStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }

    return _buildEntryFromInserted(
      id: insertedId,
      transactionType: CashTransactionType.sale,
      direction: CashDirection.inDirection,
      occurredAt: IsoDate.parseTimestamp(occurredAtIso),
      amount: amount,
      description: trimmedDesc,
      saleId: saleId,
      reversedId: null,
      balanceBefore: balances.balanceBefore,
      balanceAfter: balances.balanceAfter,
      createdByUserId: user.id,
      createdByDisplayName: user.displayName,
      status: CashTransactionStatus.posted,
      createdAt: IsoDate.parseTimestamp(createdAtIso),
    );
  }

  @override
  Future<CashLedgerEntry> reverseCashTransaction({
    required int transactionId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) {
    if (transactionId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidTransactionId,
        code: 'invalid_transaction_id',
      );
    }
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidUserId,
        code: 'invalid_user_id',
      );
    }

    return _runInTx(tx, (innerTx) async {
      final originalRow = await _dao.getRowById(transactionId, tx: innerTx);
      if (originalRow == null) {
        throw const NotFoundFailure();
      }

      final originalStatus = CashTransactionStatus.fromDbValue(
        originalRow['status']! as String,
      );
      if (originalStatus == CashTransactionStatus.reversed ||
          await _dao.hasReversalFor(transactionId, tx: innerTx)) {
        throw const AlreadyReversedFailure();
      }
      if (originalStatus != CashTransactionStatus.posted) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.cannotReverseDraft,
          code: 'cannot_reverse_draft',
        );
      }

      final originalType = CashTransactionType.fromDbValue(
        originalRow['transaction_type']! as String,
      );
      if (originalType == CashTransactionType.correction) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.cannotReverseCorrection,
          code: 'cannot_reverse_correction',
        );
      }

      final originalAmount = Money(originalRow['amount_minor']! as int);
      if (!originalAmount.isPositive) {
        throw const ValidationFailure(
          message: CashboxValidationMessages.cannotReverseZeroOpening,
          code: 'cannot_reverse_zero_opening',
        );
      }

      final originalDirection = CashDirection.fromDbValue(
        originalRow['direction']! as String,
      );
      final flippedDirection = originalDirection.flipped;
      final user = await _resolveAndVerifyUser(createdByUserId, innerTx);
      final occurredAtIso = IsoDate.formatTimestamp(occurredAt);
      final createdAt = _clock.now();
      final createdAtIso = IsoDate.formatTimestamp(createdAt);

      final balances = await _computeInsertionBalancesAndValidate(
        direction: flippedDirection,
        amount: originalAmount,
        occurredAtIso: occurredAtIso,
        tx: innerTx,
      );

      final updatedRows = await _dao.markAsReversed(transactionId, tx: innerTx);
      if (updatedRows != 1) {
        throw const AlreadyReversedFailure();
      }

      final trimmedReason = _normalizeOptionalText(reason);
      final correctionDescription = trimmedReason == null
          ? 'عكس (${originalType.arabicLabel}) رقم #$transactionId'
          : 'عكس (${originalType.arabicLabel}): $trimmedReason';

      final int insertedId;
      try {
        insertedId = await _dao.insertTransaction(
          transactionTypeDbValue: CashTransactionType.correction.dbValue,
          directionDbValue: flippedDirection.dbValue,
          occurredAtIso: occurredAtIso,
          amountMinor: originalAmount.minorAmount,
          description: correctionDescription,
          // Keep sale_id NULL on correction entries because idx_cash_transactions_sale_id
          // enforces uniqueness per sale; lineage is preserved via reversed_id.
          saleId: null,
          reversedId: transactionId,
          balanceBeforeMinor: balances.balanceBefore.minorAmount,
          balanceAfterMinor: balances.balanceAfter.minorAmount,
          createdByUserId: user.id,
          statusDbValue: CashTransactionStatus.posted.dbValue,
          createdAtIso: createdAtIso,
          tx: innerTx,
        );
      } on DatabaseException catch (error) {
        throw _translateDbException(error);
      }

      return _buildEntryFromInserted(
        id: insertedId,
        transactionType: CashTransactionType.correction,
        direction: flippedDirection,
        occurredAt: IsoDate.parseTimestamp(occurredAtIso),
        amount: originalAmount,
        description: correctionDescription,
        saleId: null,
        reversedId: transactionId,
        balanceBefore: balances.balanceBefore,
        balanceAfter: balances.balanceAfter,
        createdByUserId: user.id,
        createdByDisplayName: user.displayName,
        status: CashTransactionStatus.posted,
        createdAt: IsoDate.parseTimestamp(createdAtIso),
      );
    });
  }

  @override
  Future<CashLedgerEntry> reverseSaleCashEntry({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidSaleId,
        code: 'invalid_sale_id',
      );
    }
    final cashTxId = await _dao.findTransactionIdBySaleId(saleId, tx: tx);
    if (cashTxId == null) {
      throw const NotFoundFailure();
    }
    return reverseCashTransaction(
      transactionId: cashTxId,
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
    if (limit < 0 || offset < 0) {
      throw const ValidationFailure(
        message: CashboxValidationMessages.invalidPagination,
        code: 'invalid_pagination',
      );
    }
    if (limit == 0) {
      return const <CashLedgerEntry>[];
    }

    final timeline = await _dao.queryPostedTimeline(tx: tx);
    if (timeline.isEmpty) {
      return const <CashLedgerEntry>[];
    }

    final targetDayKey = day == null ? null : IsoDate.formatDate(day);
    final runningBalancesById = <int, ({Money before, Money after})>{};
    final matchedIds = <int>[];

    var runningMinor = 0;
    for (final row in timeline) {
      final id = row['id']! as int;
      final rowType = CashTransactionType.fromDbValue(
        row['transaction_type']! as String,
      );
      final direction = CashDirection.fromDbValue(row['direction']! as String);
      final amountMinor = row['amount_minor']! as int;
      final occurredAtIso = row['occurred_at']! as String;

      final beforeMinor = runningMinor;
      final signedDelta = direction == CashDirection.inDirection
          ? amountMinor
          : -amountMinor;
      final afterMinor = beforeMinor + signedDelta;
      runningMinor = afterMinor;

      runningBalancesById[id] = (
        before: Money(beforeMinor),
        after: Money(afterMinor),
      );

      if (type != null && rowType != type) {
        continue;
      }
      if (targetDayKey != null) {
        final rowDayKey = IsoDate.formatDate(
          IsoDate.parseTimestamp(occurredAtIso),
        );
        if (rowDayKey != targetDayKey) {
          continue;
        }
      }
      matchedIds.add(id);
    }

    // Reverse after computing chronological running balances so the ledger
    // displays newest transactions first (occurred_at DESC, id DESC) while
    // preserving exact historical balanceBefore / balanceAfter per entry.
    final newestFirstIds = matchedIds.reversed.toList(growable: false);
    if (offset >= newestFirstIds.length) {
      return const <CashLedgerEntry>[];
    }

    final endIndex = math.min(offset + limit, newestFirstIds.length);
    final pageIds = newestFirstIds.sublist(offset, endIndex);
    final detailedRows = await _dao.queryEntriesByIds(pageIds, tx: tx);
    final detailedById = <int, Map<String, Object?>>{
      for (final row in detailedRows) row['id']! as int: row,
    };
    final docsBySource = _documentsRepository == null
        ? const <int, List<DocumentAttachment>>{}
        : await _documentsRepository.listBySourceIds(
            sourceType: DocumentSourceType.cashTransaction,
            sourceIds: pageIds,
            tx: tx,
          );

    final entries = <CashLedgerEntry>[];
    for (final id in pageIds) {
      final row = detailedById[id];
      if (row == null) continue;
      final computedBalances = runningBalancesById[id]!;
      var entry = _mapRow(
        row,
        balanceBefore: computedBalances.before,
        balanceAfter: computedBalances.after,
      );
      if (_documentsRepository != null) {
        final docs = docsBySource[id] ?? const <DocumentAttachment>[];
        if (docs.isNotEmpty) {
          entry = entry.copyWith(attachment: docs.first, attachments: docs);
        } else if (entry.attachment != null) {
          entry = entry.copyWith(
            attachments: <DocumentAttachment>[entry.attachment!],
          );
        }
      } else if (entry.attachment != null) {
        entry = entry.copyWith(
          attachments: <DocumentAttachment>[entry.attachment!],
        );
      }
      entries.add(entry);
    }
    return entries;
  }

  List<PendingDocumentDraft> _mergeDrafts({
    PendingDocumentDraft? single,
    List<PendingDocumentDraft> multiple = const <PendingDocumentDraft>[],
  }) {
    if (single == null) return multiple;
    if (multiple.isEmpty) return <PendingDocumentDraft>[single];
    if (multiple.contains(single)) return multiple;
    return <PendingDocumentDraft>[single, ...multiple];
  }

  Future<List<DocumentAttachment>> _commitDocumentDrafts({
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    required TransactionContext tx,
  }) async {
    if (drafts.isEmpty) return const <DocumentAttachment>[];
    if (drafts.length == 1) {
      final committed = await _commitPendingDocumentUseCase(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: sourceId,
        draft: drafts.single,
        tx: tx,
      );
      return <DocumentAttachment>[committed];
    }
    final repo = _documentsRepository;
    if (repo != null) {
      return repo.saveAllForSource(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: sourceId,
        drafts: drafts,
        tx: tx,
      );
    }
    final committedList = <DocumentAttachment>[];
    for (final draft in drafts) {
      committedList.add(
        await _commitPendingDocumentUseCase(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: sourceId,
          draft: draft,
          tx: tx,
        ),
      );
    }
    return committedList;
  }

  Future<({int id, String displayName})> _resolveAndVerifyUser(
    int? createdByUserId,
    TransactionContext tx,
  ) async {
    final userId = createdByUserId ?? await _dao.getActiveUserId(tx: tx);
    final userRow = await _dao.getUserById(userId, tx: tx);
    if (userRow == null) {
      throw const NotFoundFailure(message: 'المستخدم المحدد غير موجود.');
    }
    if ((userRow['is_active']! as int) != 1) {
      throw const InactiveEntityFailure();
    }
    return (id: userId, displayName: userRow['display_name']! as String);
  }

  Future<void> _ensureOpeningOrAdoptZero({
    required bool adoptZeroOpeningIfMissing,
    required String occurredAtIso,
    required String createdAtIso,
    required int userId,
    required TransactionContext tx,
  }) async {
    if (await _dao.hasOpeningBalance(tx: tx)) {
      return;
    }
    if (!adoptZeroOpeningIfMissing) {
      throw const ZeroOpeningConfirmationRequiredFailure(
        target: OpeningBalanceTarget.cashbox,
      );
    }

    final balances = await _computeInsertionBalancesAndValidate(
      direction: CashDirection.inDirection,
      amount: Money.zero,
      occurredAtIso: occurredAtIso,
      tx: tx,
    );

    try {
      await _dao.insertTransaction(
        transactionTypeDbValue: CashTransactionType.opening.dbValue,
        directionDbValue: CashDirection.inDirection.dbValue,
        occurredAtIso: occurredAtIso,
        amountMinor: 0,
        description: 'رصيد افتتاحي صفري تلقائي',
        saleId: null,
        reversedId: null,
        balanceBeforeMinor: balances.balanceBefore.minorAmount,
        balanceAfterMinor: balances.balanceAfter.minorAmount,
        createdByUserId: userId,
        statusDbValue: CashTransactionStatus.posted.dbValue,
        createdAtIso: createdAtIso,
        tx: tx,
      );
    } on DatabaseException catch (error) {
      throw _translateDbException(error);
    }
  }

  Future<({Money balanceBefore, Money balanceAfter})>
  _computeInsertionBalancesAndValidate({
    required CashDirection direction,
    required Money amount,
    required String occurredAtIso,
    required TransactionContext tx,
  }) async {
    final timeline = await _dao.queryPostedTimeline(tx: tx);
    final delta = direction == CashDirection.inDirection
        ? amount.minorAmount
        : -amount.minorAmount;

    var runningMinor = 0;
    var inserted = false;
    var balanceBeforeMinor = 0;
    var balanceAfterMinor = 0;
    var minRunningAfterInsertion = 0;

    for (final row in timeline) {
      final rowOccurredAt = row['occurred_at']! as String;
      if (!inserted && rowOccurredAt.compareTo(occurredAtIso) > 0) {
        balanceBeforeMinor = runningMinor;
        balanceAfterMinor = runningMinor + delta;
        runningMinor = balanceAfterMinor;
        minRunningAfterInsertion = balanceAfterMinor;
        inserted = true;
      }

      final rowDirection = CashDirection.fromDbValue(
        row['direction']! as String,
      );
      final rowAmount = row['amount_minor']! as int;
      runningMinor += rowDirection == CashDirection.inDirection
          ? rowAmount
          : -rowAmount;

      if (inserted && runningMinor < minRunningAfterInsertion) {
        minRunningAfterInsertion = runningMinor;
      }
    }

    if (!inserted) {
      balanceBeforeMinor = runningMinor;
      balanceAfterMinor = runningMinor + delta;
      runningMinor = balanceAfterMinor;
      minRunningAfterInsertion = balanceAfterMinor;
    }

    if (direction == CashDirection.outDirection) {
      final totalBeforeMinor = runningMinor - delta;
      if (balanceAfterMinor < 0 ||
          minRunningAfterInsertion < 0 ||
          totalBeforeMinor < amount.minorAmount) {
        final bottleneckAvailable = minRunningAfterInsertion < 0
            ? minRunningAfterInsertion + amount.minorAmount
            : totalBeforeMinor;
        final safeAvailable = math.max(0, bottleneckAvailable);
        throw InsufficientCashFailure(
          availableBalance: Money(safeAvailable),
          requestedAmount: amount,
          occurredAt: IsoDate.parseTimestamp(occurredAtIso),
        );
      }
    }

    return (
      balanceBefore: Money(balanceBeforeMinor),
      balanceAfter: Money(balanceAfterMinor),
    );
  }

  static CashLedgerEntry _buildEntryFromInserted({
    required int id,
    required CashTransactionType transactionType,
    required CashDirection direction,
    required DateTime occurredAt,
    required Money amount,
    required String? description,
    required int? saleId,
    required int? reversedId,
    required Money balanceBefore,
    required Money balanceAfter,
    required int createdByUserId,
    required String createdByDisplayName,
    required CashTransactionStatus status,
    required DateTime createdAt,
    DocumentAttachment? attachment,
    List<DocumentAttachment> attachments = const <DocumentAttachment>[],
  }) {
    return CashLedgerEntry(
      id: id,
      transactionType: transactionType,
      direction: direction,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: saleId,
      reversedId: reversedId,
      balanceBefore: balanceBefore,
      balanceAfter: balanceAfter,
      createdByUserId: createdByUserId,
      createdByDisplayName: createdByDisplayName,
      status: status,
      createdAt: createdAt,
      attachment: attachment,
      attachments: attachments.isNotEmpty
          ? attachments
          : (attachment != null
                ? <DocumentAttachment>[attachment]
                : const <DocumentAttachment>[]),
    );
  }

  static CashLedgerEntry _mapRow(
    Map<String, Object?> row, {
    required Money balanceBefore,
    required Money balanceAfter,
  }) {
    final id = row['id']! as int;
    final docId = row['doc_id'] as int?;
    final attachment = docId == null
        ? null
        : DocumentAttachment(
            id: docId,
            sourceType: DocumentSourceType.cashTransaction,
            sourceId: id,
            documentType: DocumentType.fromDbValue(row['doc_type']! as String),
            relativePath: row['doc_file_path']! as String,
            originalFileName: row['doc_original_file_name'] as String?,
            createdAt: IsoDate.parseTimestamp(row['doc_created_at']! as String),
          );

    return CashLedgerEntry(
      id: id,
      transactionType: CashTransactionType.fromDbValue(
        row['transaction_type']! as String,
      ),
      direction: CashDirection.fromDbValue(row['direction']! as String),
      occurredAt: IsoDate.parseTimestamp(row['occurred_at']! as String),
      amount: Money(row['amount_minor']! as int),
      description: row['description'] as String?,
      saleId: row['sale_id'] as int?,
      reversedId: row['reversed_id'] as int?,
      balanceBefore: balanceBefore,
      balanceAfter: balanceAfter,
      createdByUserId: row['created_by']! as int,
      createdByDisplayName: row['created_by_display_name']! as String,
      status: CashTransactionStatus.fromDbValue(row['status']! as String),
      createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
      attachment: attachment,
    );
  }

  static String? _normalizeOptionalText(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static AppFailure _translateDbException(DatabaseException error) {
    final msg = error.toString();
    if (msg.contains('idx_cash_transactions_single_opening')) {
      return DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.cashbox,
        cause: error,
      );
    }
    if (msg.contains('idx_cash_transactions_reversed_id')) {
      return AlreadyReversedFailure(cause: error);
    }
    if (msg.contains('idx_cash_transactions_sale_id')) {
      return ValidationFailure(
        message: CashboxValidationMessages.duplicateSaleCashEntry,
        code: 'duplicate_sale_cash_entry',
        cause: error,
      );
    }
    if (msg.contains('Only opening cash transactions may have zero amount') ||
        msg.contains('amount_minor')) {
      return InvalidAmountFailure(cause: error);
    }
    if (msg.contains('FOREIGN KEY constraint failed')) {
      return NotFoundFailure(cause: error);
    }
    return TransactionAbortedFailure(cause: error);
  }
}
