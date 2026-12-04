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
      documentDraft: documentDraft,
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
      documentDraft: documentDraft,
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
    required PendingDocumentDraft? documentDraft,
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

      final balances = await _computeInsertionBalancesAndValidate(
        direction: CashDirection.outDirection,
        amount: amount,
        occurredAtIso: occurredAtIso,
        tx: innerTx,
      );

      final int insertedId;
      try {
        insertedId = await _dao.insertTransaction(
          transactionTypeDbValue: transactionType.dbValue,
          directionDbValue: CashDirection.outDirection.dbValue,
          occurredAtIso: occurredAtIso,
          amountMinor: amount.minorAmount,
          description: description,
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

      // Commit the attachment last inside the transaction so any validation or
      // SQL failure prevents permanent disk writes, and any document storage
      // failure rolls back the SQLite insert cleanly.
      final DocumentAttachment? committedAttachment = documentDraft == null
          ? null
          : await _commitPendingDocumentUseCase(
              sourceType: DocumentSourceType.cashTransaction,
              sourceId: insertedId,
              draft: documentDraft,
              tx: innerTx,
            );

      return _buildEntryFromInserted(
        id: insertedId,
        transactionType: transactionType,
        direction: CashDirection.outDirection,
        occurredAt: IsoDate.parseTimestamp(occurredAtIso),
        amount: amount,
        description: description,
        saleId: null,
        reversedId: null,
        balanceBefore: balances.balanceBefore,
        balanceAfter: balances.balanceAfter,
        createdByUserId: user.id,
        createdByDisplayName: user.displayName,
        status: CashTransactionStatus.posted,
        createdAt: IsoDate.parseTimestamp(createdAtIso),
        attachment: committedAttachment,
      );
    });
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

    if (offset >= matchedIds.length) {
      return const <CashLedgerEntry>[];
    }

    final endIndex = math.min(offset + limit, matchedIds.length);
    final pageIds = matchedIds.sublist(offset, endIndex);
    final detailedRows = await _dao.queryEntriesByIds(pageIds, tx: tx);

    final entries = <CashLedgerEntry>[];
    for (final row in detailedRows) {
      final id = row['id']! as int;
      final computedBalances = runningBalancesById[id]!;
      var entry = _mapRow(
        row,
        balanceBefore: computedBalances.before,
        balanceAfter: computedBalances.after,
      );
      if (entry.attachment == null &&
          _documentsRepository != null &&
          row['doc_id'] != null) {
        final fallbackAttachment = await _documentsRepository.getBySource(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: id,
          tx: tx,
        );
        if (fallbackAttachment != null) {
          entry = entry.copyWith(attachment: fallbackAttachment);
        }
      }
      entries.add(entry);
    }
    return entries;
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
