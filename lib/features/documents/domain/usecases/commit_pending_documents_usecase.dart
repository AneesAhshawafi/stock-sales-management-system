import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../entities/pending_document_draft.dart';
import '../repositories/documents_repository.dart';

/// Persists a batch of staged [PendingDocumentDraft]s to permanent `documents/`
/// storage and links them to a single operation inside [tx].
class CommitPendingDocumentsUseCase {
  const CommitPendingDocumentsUseCase(this._repository);

  final DocumentsRepository _repository;

  Future<List<DocumentAttachment>> call({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    TransactionContext? tx,
  }) async {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح لإرفاق المستندات.',
        code: 'invalid_document_source_id',
      );
    }
    if (drafts.isEmpty) {
      return const <DocumentAttachment>[];
    }
    for (final draft in drafts) {
      if (draft.tempFilePath.trim().isEmpty) {
        throw const DocumentStorageFailure();
      }
    }
    return _repository.saveAllForSource(
      sourceType: sourceType,
      sourceId: sourceId,
      drafts: drafts,
      tx: tx,
    );
  }
}
