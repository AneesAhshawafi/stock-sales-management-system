import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/inventory/data/datasources/inventory_dao.dart';
import '../../features/inventory/data/datasources/warehouses_dao.dart';
import '../../features/inventory/data/repositories/inventory_repository_impl.dart';
import '../../features/inventory/data/repositories/warehouses_repository_impl.dart';
import '../../features/inventory/domain/repositories/inventory_repository.dart';
import '../../features/inventory/domain/repositories/warehouses_repository.dart';
import '../../features/inventory/domain/usecases/create_warehouse_usecase.dart';
import '../../features/inventory/domain/usecases/get_product_balance_usecase.dart';
import '../../features/inventory/domain/usecases/get_stock_ledger_usecase.dart';
import '../../features/inventory/domain/usecases/get_stock_movement_details_usecase.dart';
import '../../features/inventory/domain/usecases/get_stock_summaries_usecase.dart';
import '../../features/inventory/domain/usecases/get_warehouses_usecase.dart';
import '../../features/inventory/domain/usecases/has_opening_balance_usecase.dart';
import '../../features/inventory/domain/usecases/is_receipt_document_required_usecase.dart';
import '../../features/inventory/domain/usecases/post_issue_usecase.dart';
import '../../features/inventory/domain/usecases/post_opening_balance_usecase.dart';
import '../../features/inventory/domain/usecases/post_receipt_usecase.dart';
import '../../features/inventory/domain/usecases/post_warehouse_transfer_usecase.dart';
import '../../features/inventory/domain/usecases/record_sale_deduction_usecase.dart';
import '../../features/inventory/domain/usecases/rename_warehouse_usecase.dart';
import '../../features/inventory/domain/usecases/resolve_active_user_id_usecase.dart';
import '../../features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';
import '../../features/inventory/domain/usecases/reverse_stock_movement_usecase.dart';
import '../../features/inventory/domain/usecases/update_sale_stock_movement_usecase.dart';
import '../../features/inventory/domain/usecases/update_stock_movement_usecase.dart';
import 'core_providers.dart';
import 'documents_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [InventoryDao] backed by [appDatabaseProvider].
final inventoryDaoProvider = FutureProvider<InventoryDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return InventoryDao(db);
}, retry: _noRetry);

/// Provides the SQLite-backed [InventoryRepository].
final inventoryRepositoryProvider = FutureProvider<InventoryRepository>((
  ref,
) async {
  final dao = await ref.watch(inventoryDaoProvider.future);
  final txRunner = await ref.watch(transactionRunnerProvider.future);
  final commitDocumentUseCase = await ref.watch(
    commitPendingDocumentUseCaseProvider.future,
  );
  final documentsRepository = await ref.watch(
    documentsRepositoryProvider.future,
  );
  final clock = ref.watch(clockProvider);
  return InventoryRepositoryImpl(
    dao: dao,
    transactionRunner: txRunner,
    commitPendingDocumentUseCase: commitDocumentUseCase,
    documentsRepository: documentsRepository,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [GetStockSummariesUseCase].
final getStockSummariesUseCaseProvider =
    FutureProvider<GetStockSummariesUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return GetStockSummariesUseCase(repository);
    }, retry: _noRetry);

/// Provides [GetProductBalanceUseCase].
final getProductBalanceUseCaseProvider =
    FutureProvider<GetProductBalanceUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return GetProductBalanceUseCase(repository);
    }, retry: _noRetry);

/// Provides [HasOpeningBalanceUseCase].
final hasOpeningBalanceUseCaseProvider =
    FutureProvider<HasOpeningBalanceUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return HasOpeningBalanceUseCase(repository);
    }, retry: _noRetry);

/// Provides [ResolveActiveUserIdUseCase].
final resolveActiveUserIdUseCaseProvider =
    FutureProvider<ResolveActiveUserIdUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return ResolveActiveUserIdUseCase(repository);
    }, retry: _noRetry);

/// Provides [PostOpeningBalanceUseCase].
final postOpeningBalanceUseCaseProvider =
    FutureProvider<PostOpeningBalanceUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return PostOpeningBalanceUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [PostReceiptUseCase].
final postReceiptUseCaseProvider = FutureProvider<PostReceiptUseCase>((
  ref,
) async {
  final repository = await ref.watch(inventoryRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return PostReceiptUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [PostIssueUseCase].
final postIssueUseCaseProvider = FutureProvider<PostIssueUseCase>((ref) async {
  final repository = await ref.watch(inventoryRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return PostIssueUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [RecordSaleDeductionUseCase] for invoice posting.
final recordSaleDeductionUseCaseProvider =
    FutureProvider<RecordSaleDeductionUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return RecordSaleDeductionUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [UpdateSaleStockMovementUseCase] for atomic invoice edits.
final updateSaleStockMovementUseCaseProvider =
    FutureProvider<UpdateSaleStockMovementUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return UpdateSaleStockMovementUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [ReverseStockMovementUseCase].
final reverseStockMovementUseCaseProvider =
    FutureProvider<ReverseStockMovementUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return ReverseStockMovementUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [ReverseSaleStockMovementUseCase] for Phase 5 invoice reversals.
final reverseSaleStockMovementUseCaseProvider =
    FutureProvider<ReverseSaleStockMovementUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return ReverseSaleStockMovementUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [GetStockLedgerUseCase].
final getStockLedgerUseCaseProvider = FutureProvider<GetStockLedgerUseCase>((
  ref,
) async {
  final repository = await ref.watch(inventoryRepositoryProvider.future);
  return GetStockLedgerUseCase(repository);
}, retry: _noRetry);

/// Provides [WarehousesDao] backed by [appDatabaseProvider].
final warehousesDaoProvider = FutureProvider<WarehousesDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return WarehousesDao(db);
}, retry: _noRetry);

/// Provides the SQLite-backed [WarehousesRepository].
final warehousesRepositoryProvider = FutureProvider<WarehousesRepository>((
  ref,
) async {
  final dao = await ref.watch(warehousesDaoProvider.future);
  return WarehousesRepositoryImpl(dao: dao);
}, retry: _noRetry);

/// Provides [GetWarehousesUseCase].
final getWarehousesUseCaseProvider = FutureProvider<GetWarehousesUseCase>((
  ref,
) async {
  final repository = await ref.watch(warehousesRepositoryProvider.future);
  return GetWarehousesUseCase(repository);
}, retry: _noRetry);

/// Provides [CreateWarehouseUseCase].
final createWarehouseUseCaseProvider = FutureProvider<CreateWarehouseUseCase>((
  ref,
) async {
  final repository = await ref.watch(warehousesRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return CreateWarehouseUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [RenameWarehouseUseCase].
final renameWarehouseUseCaseProvider = FutureProvider<RenameWarehouseUseCase>((
  ref,
) async {
  final repository = await ref.watch(warehousesRepositoryProvider.future);
  final clock = ref.watch(clockProvider);
  return RenameWarehouseUseCase(repository, clock);
}, retry: _noRetry);

/// Provides [IsReceiptDocumentRequiredUseCase].
final isReceiptDocumentRequiredUseCaseProvider =
    FutureProvider<IsReceiptDocumentRequiredUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return IsReceiptDocumentRequiredUseCase(repository);
    }, retry: _noRetry);

/// Provides [PostWarehouseTransferUseCase].
final postWarehouseTransferUseCaseProvider =
    FutureProvider<PostWarehouseTransferUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      final clock = ref.watch(clockProvider);
      return PostWarehouseTransferUseCase(repository, clock);
    }, retry: _noRetry);

/// Provides [GetStockMovementDetailsUseCase].
final getStockMovementDetailsUseCaseProvider =
    FutureProvider<GetStockMovementDetailsUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return GetStockMovementDetailsUseCase(repository);
    }, retry: _noRetry);

/// Provides [UpdateStockMovementUseCase].
final updateStockMovementUseCaseProvider =
    FutureProvider<UpdateStockMovementUseCase>((ref) async {
      final repository = await ref.watch(inventoryRepositoryProvider.future);
      return UpdateStockMovementUseCase(repository);
    }, retry: _noRetry);
