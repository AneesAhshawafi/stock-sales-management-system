import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/document_temp_directory_provider.dart';
import 'package:stock_sales_management_system/features/documents/data/storage/local_document_storage.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.value);
  final DateTime value;
  @override
  DateTime now() => value;
}

void main() {
  late Directory rootDir;
  late Directory tempDir;
  late AppPaths appPaths;
  late LocalDocumentStorage storage;

  setUp(() {
    rootDir = Directory.systemTemp.createTempSync('local_doc_root_');
    tempDir = Directory.systemTemp.createTempSync('local_doc_tmp_');
    appPaths = AppPaths.fromDirectory(rootDir);
    storage = LocalDocumentStorage(
      appPaths: appPaths,
      tempDirectoryProvider: FixedTempDirectoryProvider(tempDir),
      clock: _FixedClock(DateTime(2026, 12, 4, 14, 30)),
    );
  });

  tearDown(() {
    if (rootDir.existsSync()) rootDir.deleteSync(recursive: true);
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  group('LocalDocumentStorage', () {
    test(
      'stages temporary document outside documents/ and deletes temp only',
      () async {
        final bytes = Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0, 42]);
        final stagedPath = await storage.stageTempDocument(bytes: bytes);

        expect(p.isWithin(tempDir.path, stagedPath), isTrue);
        expect(
          Directory(appPaths.documentsDirectoryPath).existsSync(),
          isFalse,
        );
        expect(await storage.documentExists(stagedPath), isTrue);
        expect(await storage.readDocumentBytes(stagedPath), bytes);

        await storage.deleteTempDocument(stagedPath);
        expect(await storage.documentExists(stagedPath), isFalse);
        expect(await storage.readDocumentBytes(stagedPath), isNull);
      },
    );

    test('commits temp document into documents/YYYY/MM/<uuid>.jpg and refuses to delete permanent file', () async {
      final bytes = Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
      final stagedPath = await storage.stageTempDocument(bytes: bytes);

      final relativePath = await storage.commitTempDocument(
        tempFilePath: stagedPath,
      );
      expect(
        relativePath,
        matches(
          RegExp(
            r'^documents/2026/12/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.jpg$',
          ),
        ),
      );
      expect(await storage.documentExists(relativePath), isTrue);
      expect(await storage.readDocumentBytes(relativePath), bytes);

      final absPath = storage.resolveAbsolutePath(relativePath);
      expect(File(absPath).existsSync(), isTrue);

      // Must refuse deleting posted/permanent document files.
      await expectLater(
        storage.deleteTempDocument(absPath),
        throwsA(isA<DocumentStorageFailure>()),
      );
      expect(File(absPath).existsSync(), isTrue);

      // Also refuses arbitrary paths outside staging dir.
      final outsideFile = File(p.join(rootDir.path, 'outside.txt'))
        ..writeAsStringSync('keep');
      await expectLater(
        storage.deleteTempDocument(outsideFile.path),
        throwsA(isA<DocumentStorageFailure>()),
      );
      expect(outsideFile.existsSync(), isTrue);

      // Explicit committed delete removes permanent file safely after commit,
      // while rejecting path traversal outside `documents/`.
      await expectLater(
        storage.deleteCommittedDocument('documents/../secret.jpg'),
        throwsA(isA<DocumentStorageFailure>()),
      );
      await storage.deleteCommittedDocument(relativePath);
      expect(File(absPath).existsSync(), isFalse);
    });

    test(
      'rejects missing temp file on commit and path traversal on resolve',
      () async {
        await expectLater(
          storage.commitTempDocument(
            tempFilePath: p.join(tempDir.path, 'non_existent.jpg'),
          ),
          throwsA(isA<DocumentStorageFailure>()),
        );

        expect(
          () => storage.resolveAbsolutePath('documents/../secret.jpg'),
          throwsA(isA<DocumentStorageFailure>()),
        );
      },
    );
  });
}
