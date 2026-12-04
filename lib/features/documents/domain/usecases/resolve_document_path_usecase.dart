import '../services/document_storage_contract.dart';

/// Resolves a stored POSIX relative path (`documents/...`) to a safe
/// platform-native absolute file path without exposing repositories to UI.
class ResolveDocumentPathUseCase {
  const ResolveDocumentPathUseCase(this._storage);

  final DocumentStorageContract _storage;

  String call(String relativePath) =>
      _storage.resolveAbsolutePath(relativePath);
}
