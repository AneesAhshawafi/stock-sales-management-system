import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_corner_points.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_edit_params.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/repositories/documents_repository.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_image_processor.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_storage_contract.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/commit_pending_documents_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/delete_source_documents_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/discard_temp_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/get_source_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/get_source_documents_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/process_document_image_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/read_document_bytes_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/resolve_document_path_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/stage_temporary_document_usecase.dart';

class _FakeImageProcessor implements DocumentImageProcessor {
  Uint8List? lastSourceBytes;
  DocumentEditParams? lastParams;
  Uint8List resultBytes = Uint8List.fromList(<int>[1, 2, 3, 4]);

  @override
  Future<Uint8List> processImage({
    required Uint8List sourceBytes,
    required DocumentEditParams params,
  }) async {
    lastSourceBytes = sourceBytes;
    lastParams = params;
    return resultBytes;
  }
}

class _FakeStorage implements DocumentStorageContract {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  final List<String> deletedPaths = <String>[];
  int _counter = 0;

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      'documents/2026/12/doc_${++_counter}.jpg';

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    final rel = targetRelativePath ?? allocateRelativeDocumentPath();
    files[rel] = files[tempFilePath] ?? Uint8List(0);
    return rel;
  }

  @override
  Future<void> deleteTempDocument(String tempFilePath) async {
    deletedPaths.add(tempFilePath);
    files.remove(tempFilePath);
  }

  @override
  Future<void> deleteCommittedDocument(String relativePath) async {
    deletedPaths.add(relativePath);
    files.remove(relativePath);
  }

  @override
  Future<bool> documentExists(String pathOrRelativePath) async =>
      files.containsKey(pathOrRelativePath);

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) async =>
      files[pathOrRelativePath];

  @override
  String resolveAbsolutePath(String relativePath) => '/app/$relativePath';

  @override
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    final path = '/tmp/staged_${++_counter}.$extension';
    files[path] = bytes;
    return path;
  }
}

class _FakeDocumentsRepository implements DocumentsRepository {
  final Map<(DocumentSourceType, int), List<DocumentAttachment>> store =
      <(DocumentSourceType, int), List<DocumentAttachment>>{};
  final List<String> cleanedPaths = <String>[];
  int _idSeq = 0;
  TransactionContext? lastTx;

  @override
  Future<DocumentAttachment?> getBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    lastTx = tx;
    final items = store[(sourceType, sourceId)];
    if (items == null || items.isEmpty) return null;
    return items.first;
  }

  @override
  Future<List<DocumentAttachment>> listBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    lastTx = tx;
    return List<DocumentAttachment>.unmodifiable(
      store[(sourceType, sourceId)] ?? const <DocumentAttachment>[],
    );
  }

  @override
  Future<Map<int, List<DocumentAttachment>>> listBySourceIds({
    required DocumentSourceType sourceType,
    required List<int> sourceIds,
    TransactionContext? tx,
  }) async {
    lastTx = tx;
    return <int, List<DocumentAttachment>>{
      for (final sourceId in sourceIds)
        if ((store[(sourceType, sourceId)] ?? const <DocumentAttachment>[])
            .isNotEmpty)
          sourceId: List<DocumentAttachment>.unmodifiable(
            store[(sourceType, sourceId)]!,
          ),
    };
  }

  @override
  String resolveAbsolutePath(String relativePath) => '/app/$relativePath';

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
  }) async {
    lastTx = tx;
    final list = store.putIfAbsent((
      sourceType,
      sourceId,
    ), () => <DocumentAttachment>[]);
    final created = <DocumentAttachment>[];
    for (final draft in drafts) {
      final attachment = DocumentAttachment(
        id: ++_idSeq,
        sourceType: sourceType,
        sourceId: sourceId,
        documentType: draft.documentType,
        relativePath: 'documents/2026/12/att_$_idSeq.jpg',
        originalFileName: draft.originalFileName,
        createdAt: DateTime(2026, 12, 4, 10, 0),
      );
      list.add(attachment);
      created.add(attachment);
    }
    return created;
  }

  @override
  Future<List<String>> deleteByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) async {
    lastTx = tx;
    final list = store[(sourceType, sourceId)];
    if (list == null) return const <String>[];
    final deleted = <String>[];
    list.removeWhere((item) {
      if (documentIds.contains(item.id)) {
        deleted.add(item.relativePath);
        return true;
      }
      return false;
    });
    if (tx == null) {
      cleanedPaths.addAll(deleted);
    }
    return deleted;
  }

  @override
  Future<void> cleanupCommittedFiles(List<String> relativePaths) async {
    cleanedPaths.addAll(relativePaths);
  }
}

class _DummyTx implements TransactionContext {}

void main() {
  group('Documents UseCases', () {
    test(
      'ProcessDocumentImageUseCase validates input and clamps params',
      () async {
        final processor = _FakeImageProcessor();
        final useCase = ProcessDocumentImageUseCase(processor);

        await expectLater(
          useCase(
            sourceBytes: Uint8List(0),
            params: DocumentEditParams.identity,
          ),
          throwsA(isA<DocumentStorageFailure>()),
        );

        await expectLater(
          useCase(
            sourceBytes: Uint8List.fromList(<int>[10, 20]),
            params: const DocumentEditParams(
              corners: DocumentCornerPoints(
                topLeft: DocumentPoint(0, 0),
                topRight: DocumentPoint(1, 1),
                bottomRight: DocumentPoint(1, 0),
                bottomLeft: DocumentPoint(0, 1),
              ),
            ),
          ),
          throwsA(isA<ValidationFailure>()),
        );

        final result = await useCase(
          sourceBytes: Uint8List.fromList(<int>[10, 20, 30]),
          params: const DocumentEditParams(
            quarterTurns: 5,
            fineAngleDegrees: 90.0,
            brightness: 2.0,
            contrast: 5.0,
          ),
        );

        expect(result, processor.resultBytes);
        expect(processor.lastParams!.normalizedQuarterTurns, 1);
        expect(
          processor.lastParams!.fineAngleDegrees,
          DocumentEditParams.maxFineAngleDegrees,
        );
        expect(
          processor.lastParams!.brightness,
          DocumentEditParams.maxBrightness,
        );
        expect(processor.lastParams!.contrast, DocumentEditParams.maxContrast);
      },
    );

    test('StageTemporaryDocumentUseCase and DiscardTempDocumentUseCase manage staging', () async {
      final storage = _FakeStorage();
      final stage = StageTemporaryDocumentUseCase(storage);
      final discard = DiscardTempDocumentUseCase(storage);

      await expectLater(
        stage(bytes: Uint8List(0), documentType: DocumentType.receiptSlip),
        throwsA(isA<DocumentStorageFailure>()),
      );

      final draft = await stage(
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
        documentType: DocumentType.receiptSlip,
        originalFileName: '   ',
      );
      expect(draft.originalFileName, isNull);
      expect(draft.documentType, DocumentType.receiptSlip);
      expect(await storage.documentExists(draft.tempFilePath), isTrue);

      await discard('   ');
      expect(storage.deletedPaths, isEmpty);

      await discard(draft.tempFilePath);
      expect(storage.deletedPaths, <String>[draft.tempFilePath]);
      expect(await storage.documentExists(draft.tempFilePath), isFalse);
    });

    test('CommitPendingDocumentUseCase and GetSourceDocumentUseCase validate and forward tx', () async {
      final repo = _FakeDocumentsRepository();
      final commit = CommitPendingDocumentUseCase(repo);
      final getSource = GetSourceDocumentUseCase(repo);
      final tx = _DummyTx();

      const validDraft = PendingDocumentDraft(
        tempFilePath: '/tmp/staged_1.jpg',
        originalFileName: 'slip.jpg',
        documentType: DocumentType.bankDepositSlip,
      );

      expect(
        () => commit(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: 0,
          draft: validDraft,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => commit(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: 5,
          draft: const PendingDocumentDraft(
            tempFilePath: '  ',
            documentType: DocumentType.bankDepositSlip,
          ),
        ),
        throwsA(isA<DocumentStorageFailure>()),
      );

      final saved = await commit(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: 5,
        draft: validDraft,
        tx: tx,
      );
      expect(saved.sourceType, DocumentSourceType.cashTransaction);
      expect(saved.sourceId, 5);
      expect(repo.lastTx, same(tx));

      final saved2 = await commit(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: 5,
        draft: validDraft,
        tx: tx,
      );
      expect(saved2.id, greaterThan(saved.id));

      final fetched = await getSource(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: 5,
        tx: tx,
      );
      expect(fetched, saved);

      final commitAll = CommitPendingDocumentsUseCase(repo);
      final getAll = GetSourceDocumentsUseCase(repo);
      final deleteDocs = DeleteSourceDocumentsUseCase(repo);

      final batchSaved = await commitAll(
        sourceType: DocumentSourceType.sale,
        sourceId: 9,
        drafts: const <PendingDocumentDraft>[
          validDraft,
          PendingDocumentDraft(
            tempFilePath: '/tmp/staged_2.jpg',
            originalFileName: 'slip_2.jpg',
            documentType: DocumentType.saleDocument,
          ),
        ],
        tx: tx,
      );
      expect(batchSaved, hasLength(2));
      expect(
        await getAll(sourceType: DocumentSourceType.sale, sourceId: 9, tx: tx),
        hasLength(2),
      );

      final deletedPaths = await deleteDocs(
        sourceType: DocumentSourceType.sale,
        sourceId: 9,
        documentIds: <int>[batchSaved.first.id],
        tx: tx,
      );
      expect(deletedPaths, <String>[batchSaved.first.relativePath]);
      await deleteDocs.cleanupCommittedFiles(deletedPaths);
      expect(repo.cleanedPaths, contains(batchSaved.first.relativePath));
      expect(
        await getAll(sourceType: DocumentSourceType.sale, sourceId: 9, tx: tx),
        hasLength(1),
      );

      expect(
        () => getSource(sourceType: DocumentSourceType.sale, sourceId: -1),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('ReadDocumentBytesUseCase and ResolveDocumentPathUseCase delegate cleanly', () async {
      final storage = _FakeStorage();
      final readBytes = ReadDocumentBytesUseCase(storage);
      final resolvePath = ResolveDocumentPathUseCase(storage);

      expect(await readBytes('  '), isNull);
      storage.files['documents/2026/12/a.jpg'] = Uint8List.fromList(<int>[
        9,
        8,
      ]);
      expect(
        await readBytes('documents/2026/12/a.jpg'),
        Uint8List.fromList(<int>[9, 8]),
      );
      expect(
        resolvePath('documents/2026/12/a.jpg'),
        '/app/documents/2026/12/a.jpg',
      );
    });
  });
}
