import 'dart:typed_data';

import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../entities/document_type.dart';
import '../entities/pending_document_draft.dart';
import '../services/document_storage_contract.dart';

/// Writes an approved/processed image to temporary staging storage and returns
/// a [PendingDocumentDraft] without touching permanent `documents/` storage.
class StageTemporaryDocumentUseCase {
  const StageTemporaryDocumentUseCase(this._storage);

  final DocumentStorageContract _storage;

  Future<PendingDocumentDraft> call({
    required Uint8List bytes,
    required DocumentType documentType,
    String? originalFileName,
    String extension = 'jpg',
  }) async {
    if (bytes.isEmpty) {
      throw const DocumentStorageFailure();
    }

    final tempFilePath = await _storage.stageTempDocument(
      bytes: bytes,
      extension: extension,
    );
    final trimmedName = originalFileName?.trim();

    return PendingDocumentDraft(
      tempFilePath: tempFilePath,
      originalFileName: trimmedName == null || trimmedName.isEmpty
          ? null
          : trimmedName,
      documentType: documentType,
    );
  }
}
