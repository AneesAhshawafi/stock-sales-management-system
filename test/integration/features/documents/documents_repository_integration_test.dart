import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/features/documents/data/datasources/documents_dao.dart';
import 'package:stock_sales_management_system/features/documents/data/repositories/documents_repository_impl.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/local_document_storage.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';

class _TestRootDirectoryProvider implements AppRootDirectoryProvider {
  const _TestRootDirectoryProvider(this.directory);
  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);
  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

Uint8List _makeTestJpegBytes({int r = 10, int g = 100, int b = 220}) {
  final image = img.Image(width: 24, height: 24, numChannels: 3);
  for (final pxl in image) {
    pxl
      ..r = r
      ..g = g
      ..b = b;
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

List<File> _listPermanentDocumentFiles(AppPaths paths) {
  final dir = Directory(paths.documentsDirectoryPath);
  if (!dir.existsSync()) return const <File>[];
  return dir.listSync(recursive: true).whereType<File>().toList();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Directory rootDir;
  late Directory tempDir;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('docs_int_root_');
    tempDir = Directory.systemTemp.createTempSync('docs_int_tmp_');
  });

  tearDown(() async {
    for (final dir in <Directory>[rootDir, tempDir]) {
      if (!dir.existsSync()) continue;
      for (var attempt = 0; attempt < 20; attempt++) {
        try {
          dir.deleteSync(recursive: true);
          break;
        } on FileSystemException {
          if (attempt == 19) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
      }
    }
  });

  ProviderContainer createContainer({DateTime? fixedTime}) {
    return ProviderContainer(
      overrides: [
        appRootDirectoryProvider.overrideWithValue(
          _TestRootDirectoryProvider(rootDir),
        ),
        documentTempDirectoryProvider.overrideWithValue(
          FixedTempDirectoryProvider(tempDir),
        ),
        databaseFactoryProvider.overrideWithValue(databaseFactoryFfi),
        clockProvider.overrideWithValue(
          _FixedClock(fixedTime ?? DateTime(2026, 12, 4, 11, 15)),
        ),
      ],
    );
  }

  Future<({int stockMovementId, int cashTxId, int saleId})> seedSources(
    AppDatabase appDatabase,
  ) async {
    final db = await appDatabase.database;
    const now = '2026-12-04T11:00:00.000';
    final stockMovementId = await db.insert(
      DbTables.stockMovements,
      <String, Object?>{
        'movement_type': 'receipt',
        'direction': 'in',
        'occurred_at': now,
        'created_by': 1,
        'status': 'posted',
        'created_at': now,
      },
    );
    final cashTxId = await db.insert(
      DbTables.cashTransactions,
      <String, Object?>{
        'transaction_type': 'bank_deposit',
        'direction': 'out',
        'occurred_at': now,
        'amount_minor': 25000,
        'created_by': 1,
        'status': 'posted',
        'created_at': now,
      },
    );
    final saleId = await db.insert(DbTables.sales, <String, Object?>{
      'invoice_number': 'INV-20261204-0001',
      'occurred_at': now,
      'created_by': 1,
      'status': 'posted',
      'total_minor': 5000,
      'created_at': now,
    });
    return (
      stockMovementId: stockMovementId,
      cashTxId: cashTxId,
      saleId: saleId,
    );
  }

  group('DocumentsRepository & SQLite FFI integration', () {
    test('attaches multiple documents per source, lists/deletes safely, and persists relative paths across DB reopen', () async {
      final container = createContainer();
      final paths = await container.read(appPathsProvider.future);
      final appDb = await container.read(appDatabaseProvider.future);
      final txRunner = await container.read(transactionRunnerProvider.future);
      final stage = await container.read(
        stageTemporaryDocumentUseCaseProvider.future,
      );
      final commit = await container.read(
        commitPendingDocumentUseCaseProvider.future,
      );
      final commitAll = await container.read(
        commitPendingDocumentsUseCaseProvider.future,
      );
      final getSource = await container.read(
        getSourceDocumentUseCaseProvider.future,
      );
      final getSources = await container.read(
        getSourceDocumentsUseCaseProvider.future,
      );
      final deleteDocs = await container.read(
        deleteSourceDocumentsUseCaseProvider.future,
      );
      final docsRepo = await container.read(documentsRepositoryProvider.future);
      final readBytes = await container.read(
        readDocumentBytesUseCaseProvider.future,
      );
      final resolvePath = await container.read(
        resolveDocumentPathUseCaseProvider.future,
      );

      final sources = await seedSources(appDb);
      final slipBytes = _makeTestJpegBytes(r: 200, g: 30, b: 30);
      final slip2Bytes = _makeTestJpegBytes(r: 220, g: 120, b: 30);
      final depositBytes = _makeTestJpegBytes(r: 30, g: 200, b: 30);
      final saleBytes = _makeTestJpegBytes(r: 30, g: 30, b: 200);

      final stockDraft = await stage(
        bytes: slipBytes,
        documentType: DocumentType.receiptSlip,
        originalFileName: 'receipt.jpg',
      );
      final stockDraft2 = await stage(
        bytes: slip2Bytes,
        documentType: DocumentType.receiptSlip,
        originalFileName: 'receipt_2.jpg',
      );
      final cashDraft = await stage(
        bytes: depositBytes,
        documentType: DocumentType.bankDepositSlip,
        originalFileName: 'deposit.jpg',
      );
      final saleDraft = await stage(
        bytes: saleBytes,
        documentType: DocumentType.saleDocument,
        originalFileName: 'invoice.jpg',
      );

      // Staging must NOT touch permanent documents/ yet.
      expect(_listPermanentDocumentFiles(paths), isEmpty);

      // Commit multiple attachments on stockMovement, plus attachments on cash and sale.
      final savedStockList = await txRunner.runInTransaction(
        (tx) => commitAll(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: sources.stockMovementId,
          drafts: <PendingDocumentDraft>[stockDraft, stockDraft2],
          tx: tx,
        ),
      );
      final savedStock = savedStockList.first;
      final savedCash = await txRunner.runInTransaction(
        (tx) => commit(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: sources.cashTxId,
          draft: cashDraft,
          tx: tx,
        ),
      );
      final savedSale = await txRunner.runInTransaction(
        (tx) => commit(
          sourceType: DocumentSourceType.sale,
          sourceId: sources.saleId,
          draft: saleDraft,
          tx: tx,
        ),
      );

      expect(savedStockList, hasLength(2));
      expect(savedStock.relativePath, startsWith('documents/2026/12/'));
      expect(savedCash.relativePath, startsWith('documents/2026/12/'));
      expect(savedSale.relativePath, startsWith('documents/2026/12/'));
      expect(_listPermanentDocumentFiles(paths), hasLength(4));
      expect(File(stockDraft.tempFilePath).existsSync(), isFalse);
      expect(File(stockDraft2.tempFilePath).existsSync(), isFalse);

      // Additional attachment on cashTransaction and sale succeeds without limit!
      final extraCashDraft = await stage(
        bytes: slipBytes,
        documentType: DocumentType.bankDepositSlip,
        originalFileName: 'deposit_2.jpg',
      );
      final extraSaleDraft = await stage(
        bytes: slip2Bytes,
        documentType: DocumentType.saleDocument,
        originalFileName: 'invoice_2.jpg',
      );
      final extraCash = await commit(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: sources.cashTxId,
        draft: extraCashDraft,
      );
      await commit(
        sourceType: DocumentSourceType.sale,
        sourceId: sources.saleId,
        draft: extraSaleDraft,
      );
      expect(_listPermanentDocumentFiles(paths), hasLength(6));

      // Verify batch listing per source IDs.
      final batchedCash = await docsRepo.listBySourceIds(
        sourceType: DocumentSourceType.cashTransaction,
        sourceIds: <int>[sources.cashTxId, 9999],
      );
      expect(batchedCash[sources.cashTxId], hasLength(2));
      expect(batchedCash[9999], isNull);

      // Delete the extra cash attachment safely and verify file + DB cleanup.
      await deleteDocs(
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: sources.cashTxId,
        documentIds: <int>[extraCash.id],
      );
      expect(_listPermanentDocumentFiles(paths), hasLength(5));
      expect(
        await getSources(
          sourceType: DocumentSourceType.cashTransaction,
          sourceId: sources.cashTxId,
        ),
        hasLength(1),
      );

      // Verify stored DB paths are relative and persisted across DB close/reopen.
      final db = await appDb.database;
      final rawDocs = await db.query(DbTables.documents, orderBy: 'id ASC');
      expect(rawDocs, hasLength(5));
      for (final row in rawDocs) {
        final fp = row['file_path']! as String;
        expect(fp, startsWith('documents/2026/12/'));
        expect(p.isAbsolute(fp), isFalse);
      }

      expect(await readBytes(savedStock.relativePath), slipBytes);
      expect(File(resolvePath(savedStock.relativePath)).existsSync(), isTrue);
      expect(
        (await getSource(
          sourceType: DocumentSourceType.sale,
          sourceId: sources.saleId,
        ))?.id,
        savedSale.id,
      );

      container.dispose();
      await Future<void>.delayed(Duration.zero);

      // Reopen database from scratch pointing at the same rootDir.
      final reopenedContainer = createContainer();
      addTearDown(() async {
        reopenedContainer.dispose();
        await Future<void>.delayed(Duration.zero);
      });
      final reopenedGet = await reopenedContainer.read(
        getSourceDocumentUseCaseProvider.future,
      );
      final reopenedGetAll = await reopenedContainer.read(
        getSourceDocumentsUseCaseProvider.future,
      );
      final reopenedRead = await reopenedContainer.read(
        readDocumentBytesUseCaseProvider.future,
      );
      final reopenedResolve = await reopenedContainer.read(
        resolveDocumentPathUseCaseProvider.future,
      );

      final reloadedStock = await reopenedGet(
        sourceType: DocumentSourceType.stockMovement,
        sourceId: sources.stockMovementId,
      );
      expect(reloadedStock, isNotNull);
      expect(reloadedStock!.relativePath, savedStock.relativePath);
      expect(
        await reopenedGetAll(
          sourceType: DocumentSourceType.stockMovement,
          sourceId: sources.stockMovementId,
        ),
        hasLength(2),
      );
      expect(
        File(reopenedResolve(reloadedStock.relativePath)).existsSync(),
        isTrue,
      );
      expect(await reopenedRead(reloadedStock.relativePath), slipBytes);
    });

    test(
      'cancelling draft or failing DB save leaves permanent documents/ clean',
      () async {
        final container = createContainer();
        addTearDown(() async {
          container.dispose();
          await Future<void>.delayed(Duration.zero);
        });

        final paths = await container.read(appPathsProvider.future);
        final appDb = await container.read(appDatabaseProvider.future);
        final stage = await container.read(
          stageTemporaryDocumentUseCaseProvider.future,
        );
        final discard = await container.read(
          discardTempDocumentUseCaseProvider.future,
        );
        final commit = await container.read(
          commitPendingDocumentUseCaseProvider.future,
        );

        final bytes = _makeTestJpegBytes();
        final draft1 = await stage(
          bytes: bytes,
          documentType: DocumentType.expenseReceipt,
          originalFileName: 'cancel_me.jpg',
        );
        expect(File(draft1.tempFilePath).existsSync(), isTrue);

        // Cancel / discard temp draft -> temp removed, documents/ stays clean.
        await discard(draft1.tempFilePath);
        expect(File(draft1.tempFilePath).existsSync(), isFalse);
        expect(_listPermanentDocumentFiles(paths), isEmpty);

        // Failing DB FK save -> NotFoundFailure, documents/ stays clean.
        final draft2 = await stage(
          bytes: bytes,
          documentType: DocumentType.expenseReceipt,
          originalFileName: 'bad_fk.jpg',
        );
        await expectLater(
          commit(
            sourceType: DocumentSourceType.cashTransaction,
            sourceId: 99999,
            draft: draft2,
          ),
          throwsA(isA<NotFoundFailure>()),
        );
        expect(_listPermanentDocumentFiles(paths), isEmpty);
        final db = await appDb.database;
        expect(await db.query(DbTables.documents), isEmpty);

        // Missing temp file during commit -> DocumentStorageFailure, DB rolled back.
        final sources = await seedSources(appDb);
        await expectLater(
          commit(
            sourceType: DocumentSourceType.stockMovement,
            sourceId: sources.stockMovementId,
            draft: PendingDocumentDraft(
              tempFilePath: p.join(tempDir.path, 'missing_draft.jpg'),
              documentType: DocumentType.receiptSlip,
            ),
          ),
          throwsA(isA<DocumentStorageFailure>()),
        );
        expect(_listPermanentDocumentFiles(paths), isEmpty);
        expect(await db.query(DbTables.documents), isEmpty);
      },
    );

    test(
      'rolls back DB transaction when storage commit fails mid-operation',
      () async {
        final paths = AppPaths.fromDirectory(rootDir);
        final appDb = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: paths.databaseFilePath,
        );
        await appDb.open();
        addTearDown(appDb.close);

        final txRunner = SqliteTransactionRunner(appDb);
        final dao = DocumentsDao(appDb);
        final innerStorage = LocalDocumentStorage(
          appPaths: paths,
          tempDirectoryProvider: FixedTempDirectoryProvider(tempDir),
          clock: _FixedClock(DateTime(2026, 12, 4, 12, 0)),
        );
        final failingStorage = _FailOnCommitStorage(innerStorage);
        final repo = DocumentsRepositoryImpl(
          dao: dao,
          storage: failingStorage,
          transactionRunner: txRunner,
          clock: _FixedClock(DateTime(2026, 12, 4, 12, 0)),
        );

        final db = await appDb.database;
        const now = '2026-12-04T12:00:00.000';
        final saleId = await db.insert(DbTables.sales, <String, Object?>{
          'invoice_number': 'INV-20261204-0002',
          'occurred_at': now,
          'created_by': 1,
          'status': 'posted',
          'total_minor': 1000,
          'created_at': now,
        });

        final tempFilePath = await innerStorage.stageTempDocument(
          bytes: _makeTestJpegBytes(),
        );

        await expectLater(
          repo.saveForSource(
            sourceType: DocumentSourceType.sale,
            sourceId: saleId,
            draft: PendingDocumentDraft(
              tempFilePath: tempFilePath,
              documentType: DocumentType.saleDocument,
            ),
          ),
          throwsA(isA<DocumentStorageFailure>()),
        );

        // DB row must be rolled back and documents/ must stay empty.
        expect(await db.query(DbTables.documents), isEmpty);
        expect(_listPermanentDocumentFiles(paths), isEmpty);
      },
    );
  });
}

class _FailOnCommitStorage extends LocalDocumentStorage {
  _FailOnCommitStorage(this._delegate)
    : super(
        appPaths: AppPaths(Directory.systemTemp.path),
        tempDirectoryProvider: FixedTempDirectoryProvider(Directory.systemTemp),
      );

  final LocalDocumentStorage _delegate;

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) =>
      _delegate.readDocumentBytes(pathOrRelativePath);

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      _delegate.allocateRelativeDocumentPath(createdAt: createdAt);

  @override
  Future<void> deleteCommittedDocument(String relativePath) =>
      _delegate.deleteCommittedDocument(relativePath);

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    throw const DocumentStorageFailure(cause: 'Simulated disk write failure');
  }
}
