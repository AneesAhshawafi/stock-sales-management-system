import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

/// Input item for recording multiple independent expenses or bank deposits
/// in a single atomic transaction.
class CashOutflowBatchItemInput {
  const CashOutflowBatchItemInput({
    required this.amount,
    this.description,
    this.documentDrafts = const <PendingDocumentDraft>[],
  });

  final Money amount;
  final String? description;
  final List<PendingDocumentDraft> documentDrafts;
}
