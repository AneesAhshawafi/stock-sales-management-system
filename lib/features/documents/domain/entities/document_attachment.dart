import 'document_source_type.dart';
import 'document_type.dart';

/// Persisted document attachment linked to a single posted operation.
class DocumentAttachment {
  const DocumentAttachment({
    required this.id,
    required this.sourceType,
    required this.sourceId,
    required this.documentType,
    required this.relativePath,
    required this.createdAt,
    this.originalFileName,
  });

  final int id;
  final DocumentSourceType sourceType;
  final int sourceId;
  final DocumentType documentType;

  /// POSIX relative path inside the app root (e.g. `documents/2026/12/<uuid>.jpg`).
  final String relativePath;
  final String? originalFileName;
  final DateTime createdAt;

  DocumentAttachment copyWith({
    int? id,
    DocumentSourceType? sourceType,
    int? sourceId,
    DocumentType? documentType,
    String? relativePath,
    String? originalFileName,
    DateTime? createdAt,
  }) {
    return DocumentAttachment(
      id: id ?? this.id,
      sourceType: sourceType ?? this.sourceType,
      sourceId: sourceId ?? this.sourceId,
      documentType: documentType ?? this.documentType,
      relativePath: relativePath ?? this.relativePath,
      originalFileName: originalFileName ?? this.originalFileName,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DocumentAttachment &&
            other.id == id &&
            other.sourceType == sourceType &&
            other.sourceId == sourceId &&
            other.documentType == documentType &&
            other.relativePath == relativePath &&
            other.originalFileName == originalFileName &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    sourceType,
    sourceId,
    documentType,
    relativePath,
    originalFileName,
    createdAt,
  );

  @override
  String toString() {
    return 'DocumentAttachment(id: $id, sourceType: $sourceType, '
        'sourceId: $sourceId, documentType: $documentType, '
        'relativePath: $relativePath, originalFileName: $originalFileName, '
        'createdAt: $createdAt)';
  }
}
