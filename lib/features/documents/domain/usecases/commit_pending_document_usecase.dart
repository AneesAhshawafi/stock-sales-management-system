import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../entities/pending_document_draft.dart';
import '../repositories/documents_repository.dart';

/// Persists a staged [PendingDocumentDraft] to permanent `documents/` storage
/// and links it to a single operation in SQLite inside [tx].
class CommitPendingDocumentUseCase {
  const CommitPendingDocumentUseCase(this._repository);

  final DocumentsRepository _repository;

  Future<DocumentAttachment> call({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  }) {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح لإرفاق المستند.',
        code: 'invalid_document_source_id',
      );
    }
    if (draft.tempFilePath.trim().isEmpty) {
      throw const DocumentStorageFailure();
    }
    return _repository.saveForSource(
      sourceType: sourceType,
      sourceId: sourceId,
      draft: draft,
      tx: tx,
    );
  }
}
