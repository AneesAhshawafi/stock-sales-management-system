import 'dart:typed_data';

import '../services/document_storage_contract.dart';

/// Reads image bytes from a staged temporary path or a committed relative path
/// (`documents/...`) for presentation previews and PDF rendering.
class ReadDocumentBytesUseCase {
  const ReadDocumentBytesUseCase(this._storage);

  final DocumentStorageContract _storage;

  Future<Uint8List?> call(String pathOrRelativePath) {
    final trimmed = pathOrRelativePath.trim();
    if (trimmed.isEmpty) {
      return Future<Uint8List?>.value(null);
    }
    return _storage.readDocumentBytes(trimmed);
  }
}
