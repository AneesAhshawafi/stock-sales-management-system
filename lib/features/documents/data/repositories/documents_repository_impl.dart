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

/// SQLite + local disk implementation of [DocumentsRepository].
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
  }) {
    if (tx != null) {
      return _saveInTransaction(
        sourceType: sourceType,
        sourceId: sourceId,
        draft: draft,
        tx: tx,
      );
    }
    return _transactionRunner.runInTransaction(
      (innerTx) => _saveInTransaction(
        sourceType: sourceType,
        sourceId: sourceId,
        draft: draft,
        tx: innerTx,
      ),
    );
  }

  Future<DocumentAttachment> _saveInTransaction({
    required DocumentSourceType sourceType,
    required int sourceId,
    required PendingDocumentDraft draft,
    required TransactionContext tx,
  }) async {
    if (sourceId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف العملية غير صالح لإرفاق المستند.',
        code: 'invalid_document_source_id',
      );
    }

    // 1. Ensure staged temp file exists and is non-empty before DB mutation.
    final stagedBytes = await _storage.readDocumentBytes(draft.tempFilePath);
    if (stagedBytes == null || stagedBytes.isEmpty) {
      throw const DocumentStorageFailure(
        cause: 'Pending document draft is missing or empty.',
      );
    }

    // 2. Enforce max 1 attachment per operation before allocating permanent file.
    final existing = await _dao.findBySource(
      sourceType: sourceType,
      sourceId: sourceId,
      tx: tx,
    );
    if (existing != null) {
      throw const AttachmentLimitExceededFailure();
    }

    final createdAt = _clock.now();
    final createdAtIso = IsoDate.formatTimestamp(createdAt);
    final relativePath = _storage.allocateRelativeDocumentPath(
      createdAt: createdAt,
    );

    // 3. Persist DB row FIRST inside transaction so FK/UNIQUE failures never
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
      if (error.isUniqueConstraintError()) {
        throw AttachmentLimitExceededFailure(cause: error);
      }
      final msg = error.toString().toUpperCase();
      if (msg.contains('FOREIGN KEY')) {
        throw NotFoundFailure(cause: error);
      }
      throw DocumentStorageFailure(cause: error);
    }

    // 4. Write permanent file into `documents/YYYY/MM/<uuid>.jpg`. Any failure
    // throws DocumentStorageFailure and rolls back the enclosing SQLite tx.
    final committedPath = await _storage.commitTempDocument(
      tempFilePath: draft.tempFilePath,
      createdAt: createdAt,
      targetRelativePath: relativePath,
    );

    // 5. Best-effort cleanup of the staged temp file.
    try {
      await _storage.deleteTempDocument(draft.tempFilePath);
    } catch (_) {
      // Do not fail a committed operation if temp cleanup fails.
    }

    return DocumentAttachment(
      id: insertedId,
      sourceType: sourceType,
      sourceId: sourceId,
      documentType: draft.documentType,
      relativePath: committedPath,
      originalFileName: draft.originalFileName,
      createdAt: createdAt,
    );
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
