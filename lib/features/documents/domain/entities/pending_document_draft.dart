import 'document_type.dart';

/// Approved, processed document staged in temporary storage prior to posting
/// its parent operation to SQLite and permanent `documents/` storage.
class PendingDocumentDraft {
  const PendingDocumentDraft({
    required this.tempFilePath,
    required this.documentType,
    this.originalFileName,
  });

  final String tempFilePath;
  final String? originalFileName;
  final DocumentType documentType;

  PendingDocumentDraft copyWith({
    String? tempFilePath,
    String? originalFileName,
    DocumentType? documentType,
  }) {
    return PendingDocumentDraft(
      tempFilePath: tempFilePath ?? this.tempFilePath,
      originalFileName: originalFileName ?? this.originalFileName,
      documentType: documentType ?? this.documentType,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PendingDocumentDraft &&
            other.tempFilePath == tempFilePath &&
            other.originalFileName == originalFileName &&
            other.documentType == documentType);
  }

  @override
  int get hashCode => Object.hash(tempFilePath, originalFileName, documentType);

  @override
  String toString() {
    return 'PendingDocumentDraft(tempFilePath: $tempFilePath, '
        'originalFileName: $originalFileName, documentType: $documentType)';
  }
}
