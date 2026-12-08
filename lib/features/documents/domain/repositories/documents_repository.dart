import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../entities/document_attachment.dart';
import '../entities/document_source_type.dart';
import '../entities/pending_document_draft.dart';

/// Persistence contract for operation document attachments (`documents` table +
/// permanent `documents/` file storage).
///
/// Supports unlimited attachments per operation.
abstract interface class DocumentsRepository {
  /// Commits [draft] into permanent `documents/YYYY/MM/<uuid>.jpg` storage and
  /// records its link to ([sourceType], [sourceId]) inside [tx] (or a new
  /// transaction if [tx] is null).
  Future<DocumentAttachment> saveForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  });

  /// Commits all [drafts] for ([sourceType], [sourceId]) atomically inside [tx]
  /// (or a new transaction if [tx] is null).
  Future<List<DocumentAttachment>> saveAllForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    TransactionContext? tx,
  });

  /// Returns the first attached document for ([sourceType], [sourceId]), or
  /// `null` if none is attached.
  Future<DocumentAttachment?> getBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  });

  /// Returns all attached documents for ([sourceType], [sourceId]) ordered by
  /// creation order (`id ASC`).
  Future<List<DocumentAttachment>> listBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  });

  /// Batch-fetches all attached documents grouped by source ID for
  /// ([sourceType], [sourceIds]).
  Future<Map<int, List<DocumentAttachment>>> listBySourceIds({
    required DocumentSourceType sourceType,
    required List<int> sourceIds,
    TransactionContext? tx,
  });

  /// Deletes the rows matching [documentIds] linked to ([sourceType],
  /// [sourceId]) and returns the deleted relative paths so permanent disk files
  /// can be cleaned up safely once the enclosing transaction commits.
  ///
  /// When [tx] is null, commits the deletion in its own transaction and removes
  /// the disk files automatically.
  Future<List<String>> deleteByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  });

  /// Best-effort removes committed permanent files returned by
  /// [deleteByIdsForSource] after an outer transaction has committed.
  Future<void> cleanupCommittedFiles(List<String> relativePaths);

  /// Resolves a stored POSIX relative path (`documents/...`) into a safe
  /// platform-native absolute file path.
  String resolveAbsolutePath(String relativePath);
}
