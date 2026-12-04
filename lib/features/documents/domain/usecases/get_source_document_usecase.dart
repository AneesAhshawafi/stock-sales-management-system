import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../repositories/documents_repository.dart';

/// Fetches the single [DocumentAttachment] attached to ([sourceType], [sourceId]),
/// or `null` if no document is attached.
class GetSourceDocumentUseCase {
  const GetSourceDocumentUseCase(this._repository);

  final DocumentsRepository _repository;

  Future<DocumentAttachment?> call({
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
    return _repository.getBySource(
      sourceType: sourceType,
      sourceId: sourceId,
      tx: tx,
    );
  }
}
