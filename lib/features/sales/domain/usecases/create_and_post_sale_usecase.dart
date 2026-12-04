import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/record_sale_cash_entry_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/sale_stock_deduction_line.dart';
import 'package:stock_sales_management_system/features/inventory/domain/usecases/record_sale_deduction_usecase.dart';

import '../entities/sale.dart';
import '../entities/sale_line_input.dart';
import '../repositories/sales_repository.dart';

/// Atomically creates and posts a sales invoice, deducts stock, records the
/// corresponding cashbox inflow, and commits an optional document attachment
/// inside a single SQLite transaction.
class CreateAndPostSaleUseCase {
  const CreateAndPostSaleUseCase({
    required this.salesRepository,
    required this.transactionRunner,
    required this.recordSaleDeductionUseCase,
    required this.recordSaleCashEntryUseCase,
    required this.commitPendingDocumentUseCase,
    this.clock = const SystemClock(),
  });

  final SalesRepository salesRepository;
  final TransactionRunner transactionRunner;
  final RecordSaleDeductionUseCase recordSaleDeductionUseCase;
  final RecordSaleCashEntryUseCase recordSaleCashEntryUseCase;
  final CommitPendingDocumentUseCase commitPendingDocumentUseCase;
  final Clock clock;

  Future<Sale> call({
    required List<SaleLineInput> lines,
    DateTime? occurredAt,
    int? createdByUserId,
    PendingDocumentDraft? documentDraft,
    bool adoptZeroOpeningIfMissing = false,
  }) async {
    if (createdByUserId != null && createdByUserId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف المستخدم غير صالح.',
        code: 'invalid_user_id',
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

    final effectiveOccurredAt = occurredAt ?? clock.now();

    return transactionRunner.runInTransaction((tx) async {
      final userId =
          createdByUserId ?? await salesRepository.resolveActiveUserId(tx: tx);

      final sale = await salesRepository.insertPostedSale(
        occurredAt: effectiveOccurredAt,
        createdByUserId: userId,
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

      final invoiceLabel = sale.invoiceNumber ?? '#${sale.id}';

      await recordSaleDeductionUseCase(
        saleId: sale.id,
        lines: deductionLines,
        occurredAt: effectiveOccurredAt,
        description: 'فاتورة بيع $invoiceLabel',
        createdByUserId: userId,
        tx: tx,
      );

      await recordSaleCashEntryUseCase(
        saleId: sale.id,
        amount: sale.total,
        description: 'مبيعات فاتورة $invoiceLabel',
        createdByUserId: userId,
        adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
        occurredAt: effectiveOccurredAt,
        tx: tx,
      );

      if (documentDraft != null) {
        await commitPendingDocumentUseCase(
          sourceType: DocumentSourceType.sale,
          sourceId: sale.id,
          draft: documentDraft,
          tx: tx,
        );
      }

      return sale;
    });
  }
}
