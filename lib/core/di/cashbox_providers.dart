import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/cashbox/data/datasources/cashbox_dao.dart';
import '../../features/cashbox/data/repositories/cashbox_repository_impl.dart';
import '../../features/cashbox/domain/repositories/cashbox_repository.dart';
import '../../features/cashbox/domain/usecases/get_cash_ledger_usecase.dart';
import '../../features/cashbox/domain/usecases/get_cash_transaction_details_usecase.dart';
import '../../features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import '../../features/cashbox/domain/usecases/has_cash_opening_balance_usecase.dart';
import '../../features/cashbox/domain/usecases/post_bank_deposit_batch_usecase.dart';
import '../../features/cashbox/domain/usecases/post_bank_deposit_usecase.dart';
import '../../features/cashbox/domain/usecases/post_cash_expense_batch_usecase.dart';
import '../../features/cashbox/domain/usecases/post_cash_expense_usecase.dart';
import '../../features/cashbox/domain/usecases/post_cash_opening_balance_usecase.dart';
import '../../features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import '../../features/cashbox/domain/usecases/reverse_cash_transaction_usecase.dart';
import '../../features/cashbox/domain/usecases/reverse_sale_cash_entry_usecase.dart';
import '../../features/cashbox/domain/usecases/update_cash_transaction_usecase.dart';
import '../../features/cashbox/domain/usecases/update_sale_cash_entry_usecase.dart';
import 'core_providers.dart';
import 'documents_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [CashboxDao] backed by [appDatabaseProvider].
final cashboxDaoProvider = FutureProvider<CashboxDao>((ref) async {
  final appDb = await ref.watch(appDatabaseProvider.future);
  return CashboxDao(appDb);
}, retry: _noRetry);

/// Provides the [CashboxRepository] implementation.
final cashboxRepositoryProvider = FutureProvider<CashboxRepository>((
  ref,
) async {
  final dao = await ref.watch(cashboxDaoProvider.future);
  final txRunner = await ref.watch(transactionRunnerProvider.future);
  final commitDocument = await ref.watch(
    commitPendingDocumentUseCaseProvider.future,
  );
  final documentsRepository = await ref.watch(
    documentsRepositoryProvider.future,
  );
  final clock = ref.watch(clockProvider);

  return CashboxRepositoryImpl(
    dao: dao,
    transactionRunner: txRunner,
    commitPendingDocumentUseCase: commitDocument,
    documentsRepository: documentsRepository,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [GetCurrentCashBalanceUseCase].
final getCurrentCashBalanceUseCaseProvider =
    FutureProvider<GetCurrentCashBalanceUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      return GetCurrentCashBalanceUseCase(repository);
    }, retry: _noRetry);

/// Provides [HasCashOpeningBalanceUseCase].
final hasCashOpeningBalanceUseCaseProvider =
    FutureProvider<HasCashOpeningBalanceUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      return HasCashOpeningBalanceUseCase(repository);
    }, retry: _noRetry);

/// Provides [GetCashLedgerUseCase].
final getCashLedgerUseCaseProvider = FutureProvider<GetCashLedgerUseCase>((
  ref,
) async {
  final repository = await ref.watch(cashboxRepositoryProvider.future);
  return GetCashLedgerUseCase(repository);
}, retry: _noRetry);

/// Provides [PostCashOpeningBalanceUseCase].
final postCashOpeningBalanceUseCaseProvider =
    FutureProvider<PostCashOpeningBalanceUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return PostCashOpeningBalanceUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [PostCashExpenseUseCase].
final postCashExpenseUseCaseProvider = FutureProvider<PostCashExpenseUseCase>((
  ref,
) async {
  final repository = await ref.watch(cashboxRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return PostCashExpenseUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [PostBankDepositUseCase].
final postBankDepositUseCaseProvider = FutureProvider<PostBankDepositUseCase>((
  ref,
) async {
  final repository = await ref.watch(cashboxRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return PostBankDepositUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [RecordSaleCashEntryUseCase] for Phase 5 invoice posting.
final recordSaleCashEntryUseCaseProvider =
    FutureProvider<RecordSaleCashEntryUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return RecordSaleCashEntryUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [ReverseCashTransactionUseCase].
final reverseCashTransactionUseCaseProvider =
    FutureProvider<ReverseCashTransactionUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return ReverseCashTransactionUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [ReverseSaleCashEntryUseCase] for Phase 5 invoice reversal.
final reverseSaleCashEntryUseCaseProvider =
    FutureProvider<ReverseSaleCashEntryUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return ReverseSaleCashEntryUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [PostCashExpenseBatchUseCase].
final postCashExpenseBatchUseCaseProvider =
    FutureProvider<PostCashExpenseBatchUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return PostCashExpenseBatchUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [PostBankDepositBatchUseCase].
final postBankDepositBatchUseCaseProvider =
    FutureProvider<PostBankDepositBatchUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return PostBankDepositBatchUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [GetCashTransactionDetailsUseCase].
final getCashTransactionDetailsUseCaseProvider =
    FutureProvider<GetCashTransactionDetailsUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      return GetCashTransactionDetailsUseCase(repository);
    }, retry: _noRetry);

/// Provides [UpdateCashTransactionUseCase].
final updateCashTransactionUseCaseProvider =
    FutureProvider<UpdateCashTransactionUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      return UpdateCashTransactionUseCase(repository);
    }, retry: _noRetry);

/// Provides [UpdateSaleCashEntryUseCase] for atomic invoice edits.
final updateSaleCashEntryUseCaseProvider =
    FutureProvider<UpdateSaleCashEntryUseCase>((ref) async {
      final repository = await ref.watch(cashboxRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return UpdateSaleCashEntryUseCase(repository, clock);
    }, retry: _noRetry);
