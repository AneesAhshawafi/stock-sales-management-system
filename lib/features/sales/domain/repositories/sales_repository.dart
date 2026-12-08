import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

import '../entities/sale.dart';
import '../entities/sale_details.dart';
import '../entities/sale_filter.dart';
import '../entities/sale_line_input.dart';

/// Pure-Dart persistence contract for sales invoices (`sales` & `sale_lines`).
abstract interface class SalesRepository {
  /// Resolves the active local user ID from `app_settings.active_user_id`
  /// (falling back to `1`).
  Future<int> resolveActiveUserId({TransactionContext? tx});

  /// Resolves the linked sales warehouse ID from `app_settings.sales_warehouse_id`
  /// (falling back to default warehouse `1`).
  Future<int> resolveSalesWarehouseId({TransactionContext? tx});

  /// Allocates the next daily sequential `INV-YYYYMMDD-0001` invoice number
  /// for [occurredAt]'s local date, verifies all line products are active and
  /// `saleable`, verifies [warehouseId] is active, computes `line_total_minor`
  /// and `total_minor`, and inserts `sales` (`status = 'posted'`) + `sale_lines`
  /// inside [tx].
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
    int warehouseId = 1,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  });

  /// Verifies [saleId] exists and is `'posted'`, validates all [lines] are
  /// active and `saleable`, updates the sale header (`occurred_at`,
  /// `warehouse_id`, `total_minor`) and replaces `sale_lines` inside [tx].
  ///
  /// When [warehouseId] is `null`, keeps the invoice's existing warehouse.
  Future<Sale> updatePostedSale({
    required int saleId,
    required DateTime occurredAt,
    int? warehouseId,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  });

  /// Commits [addedDocuments] and deletes [removedDocumentIds] for [saleId]
  /// inside [tx], returning the deleted relative file paths so the caller can
  /// remove physical files after transaction commit.
  Future<List<String>> syncSaleDocuments({
    required int saleId,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    required TransactionContext tx,
  });

  /// Best-effort deletion of committed physical document files on disk.
  Future<void> cleanupDocumentFiles(List<String> relativePaths);

  /// Verifies [saleId] exists and is currently `'posted'`, then updates its
  /// status to `'reversed'` inside [tx].
  Future<Sale> markSaleReversed({
    required int saleId,
    required TransactionContext tx,
  });

  /// Returns sales invoices matching [filter], ordered newest-first.
  Future<List<Sale>> getSales({
    SaleFilter? filter,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  });

  /// Returns full invoice details including enriched lines, warehouse name,
  /// operator name, and attached documents.
  Future<SaleDetails> getSaleDetails(int saleId, {TransactionContext? tx});
}
