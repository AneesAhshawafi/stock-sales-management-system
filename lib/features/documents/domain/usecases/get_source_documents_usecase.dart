import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../repositories/documents_repository.dart';

/// Fetches all [DocumentAttachment]s attached to ([sourceType], [sourceId]).
class GetSourceDocumentsUseCase {
  const GetSourceDocumentsUseCase(this._repository);

  final DocumentsRepository _repository;

  Future<List<DocumentAttachment>> call({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح.',
        code: 'invalid_document_source_id',
      );
    }
    return _repository.listBySource(
      sourceType: sourceType,
      sourceId: sourceId,
      tx: tx,
    );
  }
}
