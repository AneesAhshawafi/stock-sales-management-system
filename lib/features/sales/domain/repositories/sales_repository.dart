import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/sale.dart';
import '../entities/sale_details.dart';
import '../entities/sale_filter.dart';
import '../entities/sale_line_input.dart';

/// Pure-Dart persistence contract for sales invoices (`sales` & `sale_lines`).
abstract interface class SalesRepository {
  /// Resolves the active local user ID from `app_settings.active_user_id`
  /// (falling back to `1`).
  Future<int> resolveActiveUserId({TransactionContext? tx});

  /// Allocates the next daily sequential `INV-YYYYMMDD-0001` invoice number
  /// for [occurredAt]'s local date, verifies all line products are active and
  /// `saleable`, computes `line_total_minor` and `total_minor`, and inserts
  /// `sales` (`status = 'posted'`) + `sale_lines` inside [tx].
  Future<Sale> insertPostedSale({
    required DateTime occurredAt,
    required int createdByUserId,
    required List<SaleLineInput> lines,
    required TransactionContext tx,
  });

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

  /// Returns full invoice details including enriched lines, operator name,
  /// and optional attached document.
  Future<SaleDetails> getSaleDetails(int saleId, {TransactionContext? tx});
}
