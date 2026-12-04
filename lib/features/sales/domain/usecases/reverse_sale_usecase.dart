import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/reverse_sale_stock_movement_usecase.dart';

import '../entities/sale.dart';
import '../repositories/sales_repository.dart';

/// Atomically reverses a posted sales invoice, restoring deducted stock and
/// reversing the cashbox inflow inside a single SQLite transaction.
class ReverseSaleUseCase {
  const ReverseSaleUseCase({
    required this.salesRepository,
    required this.transactionRunner,
    required this.reverseSaleStockMovementUseCase,
    required this.reverseSaleCashEntryUseCase,
    this.clock = const SystemClock(),
  });

  final SalesRepository salesRepository;
  final TransactionRunner transactionRunner;
  final ReverseSaleStockMovementUseCase reverseSaleStockMovementUseCase;
  final ReverseSaleCashEntryUseCase reverseSaleCashEntryUseCase;
  final Clock clock;

  Future<Sale> call({
    required int saleId,
    int? createdByUserId,
    DateTime? occurredAt,
    String? reason,
  }) async {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف المستخدم غير صالح.',
        code: 'invalid_user_id',
      );
    }

    final effectiveOccurredAt = occurredAt ?? clock.now();
    final trimmedReason = reason?.trim();
    final normalizedReason = (trimmedReason == null || trimmedReason.isEmpty)
        ? null
        : trimmedReason;

    return transactionRunner.runInTransaction((tx) async {
      final userId =
          createdByUserId ?? await salesRepository.resolveActiveUserId(tx: tx);

      final reversedSale = await salesRepository.markSaleReversed(
        saleId: saleId,
        tx: tx,
      );

      await reverseSaleStockMovementUseCase(
        saleId: saleId,
        occurredAt: effectiveOccurredAt,
        reason: normalizedReason,
        createdByUserId: userId,
        tx: tx,
      );

      await reverseSaleCashEntryUseCase(
        saleId: saleId,
        occurredAt: effectiveOccurredAt,
        reason: normalizedReason,
        createdByUserId: userId,
        tx: tx,
      );

      return reversedSale;
    });
  }
}
