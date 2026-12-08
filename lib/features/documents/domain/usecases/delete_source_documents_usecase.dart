import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_source_type.dart';
import '../repositories/documents_repository.dart';

/// Deletes specified attached documents for ([sourceType], [sourceId]).
///
/// When called with an enclosing [tx], returns deleted relative file paths so
/// callers invoke [cleanupCommittedFiles] only after the transaction commits.
class DeleteSourceDocumentsUseCase {
  const DeleteSourceDocumentsUseCase(this._repository);

  final DocumentsRepository _repository;

  Future<List<String>> call({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح.',
        code: 'invalid_document_source_id',
      );
    }
    return _repository.deleteByIdsForSource(
      sourceType: sourceType,
      sourceId: sourceId,
      documentIds: documentIds,
      tx: tx,
    );
  }

  Future<void> cleanupCommittedFiles(List<String> relativePaths) {
    return _repository.cleanupCommittedFiles(relativePaths);
  }
}
