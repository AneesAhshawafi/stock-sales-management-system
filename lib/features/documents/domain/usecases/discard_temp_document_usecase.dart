import '../services/document_storage_contract.dart';

/// Removes an unposted temporary document draft from staging storage.
///
/// Safe to call with blank paths; never deletes permanent `documents/` files.
class DiscardTempDocumentUseCase {
  const DiscardTempDocumentUseCase(this._storage);

  final DocumentStorageContract _storage;

  Future<void> call(String tempFilePath) async {
    final trimmed = tempFilePath.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _storage.deleteTempDocument(trimmed);
  }
}
