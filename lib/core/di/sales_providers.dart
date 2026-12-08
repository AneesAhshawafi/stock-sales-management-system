import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/sales/data/datasources/sales_dao.dart';
import '../../features/sales/data/repositories/sales_repository_impl.dart';
import '../../features/sales/domain/repositories/sales_repository.dart';
import '../../features/sales/domain/usecases/create_and_post_sale_usecase.dart';
import '../../features/sales/domain/usecases/get_sale_details_usecase.dart';
import '../../features/sales/domain/usecases/get_sales_usecase.dart';
import '../../features/sales/domain/usecases/reverse_sale_usecase.dart';
import '../../features/sales/domain/usecases/update_sale_usecase.dart';
import 'cashbox_providers.dart';
import 'core_providers.dart';
import 'documents_providers.dart';
import 'inventory_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [SalesDao] backed by [appDatabaseProvider].
final salesDaoProvider = FutureProvider<SalesDao>((ref) async {
  final appDb = await ref.watch(appDatabaseProvider.future);
  return SalesDao(appDb);
}, retry: _noRetry);

/// Provides the SQLite-backed [SalesRepository] implementation.
final salesRepositoryProvider = FutureProvider<SalesRepository>((ref) async {
  final dao = await ref.watch(salesDaoProvider.future);
  final documentsRepository = await ref.watch(
    documentsRepositoryProvider.future,
  );
  final clock = ref.watch(clockProvider);

  return SalesRepositoryImpl(
    dao: dao,
    documentsRepository: documentsRepository,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [GetSalesUseCase].
final getSalesUseCaseProvider = FutureProvider<GetSalesUseCase>((ref) async {
  final repository = await ref.watch(salesRepositoryProvider.future);
  return GetSalesUseCase(repository);
}, retry: _noRetry);

/// Provides [GetSaleDetailsUseCase].
final getSaleDetailsUseCaseProvider = FutureProvider<GetSaleDetailsUseCase>((
  ref,
) async {
  final repository = await ref.watch(salesRepositoryProvider.future);
  return GetSaleDetailsUseCase(repository);
}, retry: _noRetry);

/// Provides [CreateAndPostSaleUseCase] coordinating sales, stock deduction,
/// cashbox inflow, and optional document attachment atomically.
final createAndPostSaleUseCaseProvider =
    FutureProvider<CreateAndPostSaleUseCase>((ref) async {
      final salesRepository = await ref.watch(salesRepositoryProvider.future);
      final txRunner = await ref.watch(transactionRunnerProvider.future);
      final recordSaleDeduction = await ref.watch(
        recordSaleDeductionUseCaseProvider.future,
      );
      final recordSaleCashEntry = await ref.watch(
        recordSaleCashEntryUseCaseProvider.future,
      );
      final commitPendingDocument = await ref.watch(
        commitPendingDocumentUseCaseProvider.future,
      );
      final clock = ref.watch(clockProvider);

      return CreateAndPostSaleUseCase(
        salesRepository: salesRepository,
        transactionRunner: txRunner,
        recordSaleDeductionUseCase: recordSaleDeduction,
        recordSaleCashEntryUseCase: recordSaleCashEntry,
        commitPendingDocumentUseCase: commitPendingDocument,
        clock: clock,
      );
    }, retry: _noRetry);

/// Provides [UpdateSaleUseCase] coordinating atomic in-place edits of posted
/// invoices, stock deductions, cashbox inflow, and attachments.
final updateSaleUseCaseProvider = FutureProvider<UpdateSaleUseCase>((
  ref,
) async {
  final salesRepository = await ref.watch(salesRepositoryProvider.future);
  final txRunner = await ref.watch(transactionRunnerProvider.future);
  final updateSaleStockMovement = await ref.watch(
    updateSaleStockMovementUseCaseProvider.future,
  );
  final updateSaleCashEntry = await ref.watch(
    updateSaleCashEntryUseCaseProvider.future,
  );

  return UpdateSaleUseCase(
    salesRepository: salesRepository,
    transactionRunner: txRunner,
    updateSaleStockMovementUseCase: updateSaleStockMovement,
    updateSaleCashEntryUseCase: updateSaleCashEntry,
  );
}, retry: _noRetry);

/// Provides [ReverseSaleUseCase] coordinating invoice, stock, and cashbox
/// reversal atomically.
final reverseSaleUseCaseProvider = FutureProvider<ReverseSaleUseCase>((
  ref,
) async {
  final salesRepository = await ref.watch(salesRepositoryProvider.future);
  final txRunner = await ref.watch(transactionRunnerProvider.future);
  final reverseSaleStockMovement = await ref.watch(
    reverseSaleStockMovementUseCaseProvider.future,
  );
  final reverseSaleCashEntry = await ref.watch(
    reverseSaleCashEntryUseCaseProvider.future,
  );
  final clock = ref.watch(clockProvider);

  return ReverseSaleUseCase(
    salesRepository: salesRepository,
    transactionRunner: txRunner,
    reverseSaleStockMovementUseCase: reverseSaleStockMovement,
    reverseSaleCashEntryUseCase: reverseSaleCashEntry,
    clock: clock,
  );
}, retry: _noRetry);
