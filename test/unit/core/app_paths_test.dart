import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:stock_sales_management_system/core/data/app_paths.dart';

class _FakeRootProvider implements AppRootDirectoryProvider {
  const _FakeRootProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getRootDirectory() async => directory;
}

void main() {
  group('AppPaths', () {
    test('builds database and documents paths from root directory', () {
      final rootDir = Directory(
        p.join(Directory.systemTemp.path, 'ssms_test_root'),
      );
      final paths = AppPaths.fromDirectory(rootDir);

      expect(
        paths.databaseFilePath,
        p.join(paths.rootPath, AppPaths.defaultDatabaseFileName),
      );
      expect(
        paths.documentsDirectoryPath,
        p.join(paths.rootPath, AppPaths.documentsFolderName),
      );
    });

    test('resolves asynchronously via AppRootDirectoryProvider', () async {
      final rootDir = Directory(
        p.join(Directory.systemTemp.path, 'ssms_async_root'),
      );
      final paths = await AppPaths.resolve(
        directoryProvider: _FakeRootProvider(rootDir),
        databaseFileName: 'custom.db',
      );

      expect(paths.rootPath, p.normalize(rootDir.path));
      expect(paths.databaseFilePath, p.join(paths.rootPath, 'custom.db'));
    });

    test(
      'builds POSIX relative document paths documents/YYYY/MM/<uuid>.jpg',
      () {
        final paths = AppPaths(Directory.systemTemp.path);
        final date = DateTime(2026, 4, 9, 15, 30);

        final explicit = paths.buildRelativeDocumentPath(
          date: date,
          id: 'abc-123',
        );
        expect(explicit, 'documents/2026/04/abc-123.jpg');

        final generated = paths.buildRelativeDocumentPath(date: date);
        expect(
          generated,
          matches(
            RegExp(
              r'^documents/2026/04/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.jpg$',
            ),
          ),
        );
        expect(generated, isNot(paths.buildRelativeDocumentPath(date: date)));
      },
    );

    test('resolves relative document paths safely and rejects traversal', () {
      final paths = AppPaths(
        p.join(Directory.systemTemp.path, 'ssms_safe_root'),
      );

      final resolved = paths.resolveRelativeDocumentPath(
        'documents/2026/12/receipt-1.jpg',
      );
      expect(
        resolved,
        p.join(paths.rootPath, 'documents', '2026', '12', 'receipt-1.jpg'),
      );

      for (final unsafe in [
        '',
        '../secret.jpg',
        'documents/../secret.jpg',
        '/etc/passwd',
        r'C:\Windows\system.ini',
        r'documents\2026\12\file.jpg',
        'other/2026/12/file.jpg',
        'documents',
      ]) {
        expect(
          () => paths.resolveRelativeDocumentPath(unsafe),
          throwsArgumentError,
          reason: 'Expected "$unsafe" to be rejected',
        );
      }
    });
  });
}
