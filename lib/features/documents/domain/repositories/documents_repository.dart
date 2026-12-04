import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../entities/pending_document_draft.dart';

/// Persistence contract for operation document attachments (`documents` table +
/// permanent `documents/` file storage).
abstract interface class DocumentsRepository {
  /// Commits [draft] into permanent `documents/YYYY/MM/<uuid>.jpg` storage and
  /// records its link to ([sourceType], [sourceId]) inside [tx] (or a new
  /// transaction if [tx] is null).
  ///
  /// Enforces at most 1 attachment per operation and leaves permanent storage
  /// clean if database persistence fails.
  Future<DocumentAttachment> saveForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  });

  /// Returns the single attached document for ([sourceType], [sourceId]), or
  /// `null` if none is attached.
  Future<DocumentAttachment?> getBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  });

  /// Resolves a stored POSIX relative path (`documents/...`) into a safe
  /// platform-native absolute file path.
  String resolveAbsolutePath(String relativePath);
}
