import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/update_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/update_sale_stock_movement_usecase.dart';

import '../entities/sale.dart';
import '../entities/sale_line_input.dart';
import '../repositories/sales_repository.dart';

/// Atomically edits an existing posted sales invoice in-place alongside its
/// linked stock deduction, cashbox inflow, and document attachments inside a
/// single SQLite transaction.
class UpdateSaleUseCase {
  const UpdateSaleUseCase({
    required this.salesRepository,
    required this.transactionRunner,
    required this.updateSaleStockMovementUseCase,
    required this.updateSaleCashEntryUseCase,
  });

  final SalesRepository salesRepository;
  final TransactionRunner transactionRunner;
  final UpdateSaleStockMovementUseCase updateSaleStockMovementUseCase;
  final UpdateSaleCashEntryUseCase updateSaleCashEntryUseCase;

  Future<Sale> call({
    required int saleId,
    required List<SaleLineInput> lines,
    required DateTime occurredAt,
    int? warehouseId,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
  }) async {
    if (saleId <= 0) {
      throw const NotFoundFailure();
    }
    if (warehouseId != null && warehouseId <= 0) {
      throw const ValidationFailure(
        message: 'اختر المخزن.',
        code: 'warehouse_required',
      );
    }
    if (lines.isEmpty) {
      throw const EmptyInvoiceFailure();
    }
    for (final line in lines) {
      if (line.productId <= 0) {
        throw const ValidationFailure(
          message: 'اختر المنتج.',
          code: 'product_required',
        );
      }
      if (!line.quantity.isPositive) {
        throw const InvalidQuantityFailure();
      }
      if (!line.unitPrice.isPositive || !line.lineTotal.isPositive) {
        throw const InvalidPriceFailure();
      }
    }

    final result = await transactionRunner.runInTransaction((tx) async {
      final updatedSale = await salesRepository.updatePostedSale(
        saleId: saleId,
        occurredAt: occurredAt,
        warehouseId: warehouseId,
        lines: lines,
        tx: tx,
      );

      final deductionLines = lines
          .map(
            (line) => SaleStockDeductionLine(
              productId: line.productId,
              quantity: line.quantity,
            ),
          )
          .toList(growable: false);

      final invoiceLabel = updatedSale.invoiceNumber ?? '#${updatedSale.id}';

      await updateSaleStockMovementUseCase(
        saleId: saleId,
        lines: deductionLines,
        warehouseId: updatedSale.warehouseId,
        occurredAt: occurredAt,
        description: 'فاتورة بيع $invoiceLabel',
        tx: tx,
      );

      await updateSaleCashEntryUseCase(
        saleId: saleId,
        newAmount: updatedSale.total,
        occurredAt: occurredAt,
        description: 'مبيعات فاتورة $invoiceLabel',
        tx: tx,
      );

      final deletedPaths = await salesRepository.syncSaleDocuments(
        saleId: saleId,
        addedDocuments: addedDocuments,
        removedDocumentIds: removedDocumentIds,
        tx: tx,
      );

      return (sale: updatedSale, deletedPaths: deletedPaths);
    });

    if (result.deletedPaths.isNotEmpty) {
      await salesRepository.cleanupDocumentFiles(result.deletedPaths);
    }

    return result.sale;
  }
}
