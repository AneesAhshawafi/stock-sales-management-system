import 'dart:typed_data';

/// Pure-Dart contract for temporary document staging and committing approved
/// document images into `documents/YYYY/MM/<uuid>.jpg`.
///
/// Posted/committed permanent document files are immutable and must never be
/// deleted through this contract.
abstract interface class DocumentStorageContract {
  /// Writes image [bytes] to an isolated temporary staging file and returns the
  /// temporary file path.
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  });

  /// Allocates a relative POSIX path inside `documents/YYYY/MM/<uuid>.jpg`.
  String allocateRelativeDocumentPath({DateTime? createdAt});

  /// Copies a staged temporary file at [tempFilePath] into permanent storage at
  /// [targetRelativePath] (or a newly allocated path inside
  /// `documents/YYYY/MM/<uuid>.jpg`), verifies the output file exists, and
  /// returns the committed POSIX relative path.
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  });

  /// Deletes ONLY a staged temporary file inside the staging directory.
  ///
  /// Refuses to delete files inside permanent `documents/` storage.
  Future<void> deleteTempDocument(String tempFilePath);

  /// Deletes a permanent committed file inside `documents/` by its relative
  /// POSIX path. Should ONLY be invoked after its DB row has been deleted in
  /// a committed transaction (e.g. when editing operation attachments).
  Future<void> deleteCommittedDocument(String relativePath);

  /// Reads raw bytes from either a temporary file path or a relative POSIX
  /// document path (`documents/...`). Returns `null` if not found.
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath);

  /// Returns whether a temporary file path or relative POSIX document path
  /// exists on disk.
  Future<bool> documentExists(String pathOrRelativePath);

  /// Resolves a stored POSIX relative path (`documents/...`) to a safe
  /// platform-native absolute file path.
  String resolveAbsolutePath(String relativePath);
}
