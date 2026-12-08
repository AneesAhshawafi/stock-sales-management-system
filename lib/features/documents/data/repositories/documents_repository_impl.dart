import 'package:sqflite/sqflite.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../../domain/entities/document_attachment.dart';
import '../../domain/entities/document_source_type.dart';
import '../../domain/entities/document_type.dart';
import '../../domain/entities/pending_document_draft.dart';
import '../../domain/repositories/documents_repository.dart';
import '../../domain/services/document_storage_contract.dart';
import '../datasources/documents_dao.dart';

/// SQLite + local disk implementation of [DocumentsRepository] supporting
/// unlimited attachments per operation.
class DocumentsRepositoryImpl implements DocumentsRepository {
  const DocumentsRepositoryImpl({
    required this._dao,
    required this._storage,
    required this._transactionRunner,
    this._clock = const SystemClock(),
  });

  final DocumentsDao _dao;
  final DocumentStorageContract _storage;
  final TransactionRunner _transactionRunner;
  final Clock _clock;

  @override
  Future<DocumentAttachment> saveForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    TransactionContext? tx,
  }) async {
    final saved = await saveAllForSource(
      sourceType: sourceType,
      sourceId: sourceId,
      drafts: <PendingDocumentDraft>[draft],
      tx: tx,
    );
    return saved.single;
  }

  @override
  Future<List<DocumentAttachment>> saveAllForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    TransactionContext? tx,
  }) {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح لإرفاق المستند.',
        code: 'invalid_document_source_id',
      );
    }
    if (drafts.isEmpty) {
      return Future<List<DocumentAttachment>>.value(
        const <DocumentAttachment>[],
      );
    }
    if (tx != null) {
      return _saveAllInTransaction(
        sourceType: sourceType,
        sourceId: sourceId,
        drafts: drafts,
        tx: tx,
      );
    }
    return _transactionRunner.runInTransaction(
      (innerTx) => _saveAllInTransaction(
        sourceType: sourceType,
        sourceId: sourceId,
        drafts: drafts,
        tx: innerTx,
      ),
    );
  }

  Future<List<DocumentAttachment>> _saveAllInTransaction({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<PendingDocumentDraft> drafts,
    required TransactionContext tx,
  }) async {
    final committedDiskPaths = <String>[];
    final stagedTempPathsToDelete = <String>[];
    final savedAttachments = <DocumentAttachment>[];

    try {
      for (final draft in drafts) {
        // 1. Ensure staged temp file exists and is non-empty before DB mutation.
        final stagedBytes = await _storage.readDocumentBytes(
          draft.tempFilePath,
        );
        if (stagedBytes == null || stagedBytes.isEmpty) {
          throw const DocumentStorageFailure(
            cause: 'Pending document draft is missing or empty.',
          );
        }

        final createdAt = _clock.now();
        final createdAtIso = IsoDate.formatTimestamp(createdAt);
        final relativePath = _storage.allocateRelativeDocumentPath(
          createdAt: createdAt,
        );

        // 2. Persist DB row FIRST inside transaction so FK/SQL failures never
        // leave orphaned files in `documents/`.
        final int insertedId;
        try {
          insertedId = await _dao.insertDocument(
            sourceType: sourceType,
            sourceId: sourceId,
            documentType: draft.documentType.dbValue,
            filePath: relativePath,
            originalFileName: draft.originalFileName,
            createdAt: createdAtIso,
            tx: tx,
          );
        } on DatabaseException catch (error) {
          final msg = error.toString().toUpperCase();
          if (msg.contains('FOREIGN KEY')) {
            throw NotFoundFailure(cause: error);
          }
          throw DocumentStorageFailure(cause: error);
        }

        // 3. Write permanent file into `documents/YYYY/MM/<uuid>.jpg`.
        final committedPath = await _storage.commitTempDocument(
          tempFilePath: draft.tempFilePath,
          createdAt: createdAt,
          targetRelativePath: relativePath,
        );
        committedDiskPaths.add(committedPath);
        stagedTempPathsToDelete.add(draft.tempFilePath);

        savedAttachments.add(
          DocumentAttachment(
            id: insertedId,
            sourceType: sourceType,
            sourceId: sourceId,
            documentType: draft.documentType,
            relativePath: committedPath,
            originalFileName: draft.originalFileName,
            createdAt: createdAt,
          ),
        );
      }
    } catch (_) {
      // Roll back any permanent files written during this failed batch so disk
      // stays consistent with the rolled-back SQLite transaction.
      await cleanupCommittedFiles(committedDiskPaths);
      rethrow;
    }

    // 4. Best-effort cleanup of the staged temp files once all entries succeeded.
    for (final tempPath in stagedTempPathsToDelete) {
      try {
        await _storage.deleteTempDocument(tempPath);
      } catch (_) {
        // Do not fail a committed operation if temp cleanup fails.
      }
    }

    return List<DocumentAttachment>.unmodifiable(savedAttachments);
  }

  @override
  Future<DocumentAttachment?> getBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    if (sourceId <= 0) {
      return null;
    }
    final row = await _dao.findBySource(
      sourceType: sourceType,
      sourceId: sourceId,
      tx: tx,
    );
    if (row == null) {
      return null;
    }
    return _mapRow(row, sourceType: sourceType, sourceId: sourceId);
  }

  @override
  Future<List<DocumentAttachment>> listBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    if (sourceId <= 0) {
      return const <DocumentAttachment>[];
    }
    final rows = await _dao.listBySource(
      sourceType: sourceType,
      sourceId: sourceId,
      tx: tx,
    );
    return rows
        .map((row) => _mapRow(row, sourceType: sourceType, sourceId: sourceId))
        .toList(growable: false);
  }

  @override
  Future<Map<int, List<DocumentAttachment>>> listBySourceIds({
    required DocumentSourceType sourceType,
    required List<int> sourceIds,
    TransactionContext? tx,
  }) async {
    final validIds = sourceIds.where((id) => id > 0).toSet().toList();
    if (validIds.isEmpty) {
      return const <int, List<DocumentAttachment>>{};
    }
    final rows = await _dao.listBySourceIds(
      sourceType: sourceType,
      sourceIds: validIds,
      tx: tx,
    );
    final grouped = <int, List<DocumentAttachment>>{};
    final fkColumn = sourceType.columnName;
    for (final row in rows) {
      final sourceId = row[fkColumn] as int?;
      if (sourceId == null) continue;
      grouped
          .putIfAbsent(sourceId, () => <DocumentAttachment>[])
          .add(_mapRow(row, sourceType: sourceType, sourceId: sourceId));
    }
    return <int, List<DocumentAttachment>>{
      for (final entry in grouped.entries)
        entry.key: List<DocumentAttachment>.unmodifiable(entry.value),
    };
  }

  @override
  Future<List<String>> deleteByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) async {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح.',
        code: 'invalid_document_source_id',
      );
    }
    final uniqueIds = documentIds.where((id) => id > 0).toSet().toList();
    if (uniqueIds.isEmpty) {
      return const <String>[];
    }

    Future<List<String>> performDelete(TransactionContext activeTx) async {
      final rows = await _dao.findRowsByIdsForSource(
        sourceType: sourceType,
        sourceId: sourceId,
        documentIds: uniqueIds,
        tx: activeTx,
      );
      if (rows.isEmpty) {
        return const <String>[];
      }
      final matchedIds = rows
          .map((r) => r['id']! as int)
          .toList(growable: false);
      final paths = rows
          .map((r) => r['file_path']! as String)
          .toList(growable: false);
      await _dao.deleteByIdsForSource(
        sourceType: sourceType,
        sourceId: sourceId,
        documentIds: matchedIds,
        tx: activeTx,
      );
      return List<String>.unmodifiable(paths);
    }

    if (tx != null) {
      return performDelete(tx);
    }

    final deletedPaths = await _transactionRunner.runInTransaction(
      performDelete,
    );
    await cleanupCommittedFiles(deletedPaths);
    return deletedPaths;
  }

  @override
  Future<void> cleanupCommittedFiles(List<String> relativePaths) async {
    for (final relPath in relativePaths) {
      try {
        await _storage.deleteCommittedDocument(relPath);
      } catch (_) {
        // Best-effort post-commit disk cleanup.
      }
    }
  }

  @override
  String resolveAbsolutePath(String relativePath) =>
      _storage.resolveAbsolutePath(relativePath);

  DocumentAttachment _mapRow(
    Map<String, Object?> row, {
    required DocumentSourceType sourceType,
    required int sourceId,
  }) {
    return DocumentAttachment(
      id: row['id']! as int,
      sourceType: sourceType,
      sourceId: sourceId,
      documentType: DocumentType.fromDbValue(row['document_type']! as String),
      relativePath: row['file_path']! as String,
      originalFileName: row['original_file_name'] as String?,
      createdAt: IsoDate.parseTimestamp(row['created_at']! as String),
    );
  }
}
