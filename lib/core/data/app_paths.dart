import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Abstraction for resolving the app's persistent private root directory.
abstract interface class AppRootDirectoryProvider {
  Future<Directory> getRootDirectory();
}

/// Default [AppRootDirectoryProvider] backed by `path_provider`'s
/// application documents directory.
class PathProviderRootDirectoryProvider implements AppRootDirectoryProvider {
  const PathProviderRootDirectoryProvider();

  @override
  Future<Directory> getRootDirectory() => getApplicationDocumentsDirectory();
}

/// Manages local application storage paths for SQLite and relative document
/// attachment files (`documents/YYYY/MM/<uuid>.jpg`).
class AppPaths {
  AppPaths(String rootPath, {this.databaseFileName = defaultDatabaseFileName})
    : rootPath = p.normalize(rootPath);

  factory AppPaths.fromDirectory(
    Directory directory, {
    String databaseFileName = defaultDatabaseFileName,
  }) {
    return AppPaths(directory.path, databaseFileName: databaseFileName);
  }

  /// Resolves [AppPaths] asynchronously via [directoryProvider].
  static Future<AppPaths> resolve({
    AppRootDirectoryProvider directoryProvider =
        const PathProviderRootDirectoryProvider(),
    String databaseFileName = defaultDatabaseFileName,
  }) async {
    final dir = await directoryProvider.getRootDirectory();
    return AppPaths.fromDirectory(dir, databaseFileName: databaseFileName);
  }

  static const String defaultDatabaseFileName = 'stock_sales.db';
  static const String documentsFolderName = 'documents';

  static final Random _secureRandom = Random.secure();
  static final RegExp _invalidIdChars = RegExp(r'[\\/\s]|\.\.');

  /// Persistent app root directory path.
  final String rootPath;

  /// SQLite database file name inside [rootPath].
  final String databaseFileName;

  /// Full platform-native path to the SQLite database file.
  String get databaseFilePath => p.join(rootPath, databaseFileName);

  /// Full platform-native path to the `documents/` directory.
  String get documentsDirectoryPath => p.join(rootPath, documentsFolderName);

  /// Generates an RFC-4122 version 4 UUID string for unique document filenames.
  static String generateUuidV4([Random? random]) {
    final rng = random ?? _secureRandom;
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  /// Builds a POSIX relative document path (`documents/YYYY/MM/<uuid>.jpg`)
  /// suitable for storing in SQLite `documents.file_path` and backup archives.
  String buildRelativeDocumentPath({
    DateTime? date,
    String? id,
    String extension = 'jpg',
  }) {
    final localDate = (date ?? DateTime.now()).toLocal();
    final year = localDate.year.toString().padLeft(4, '0');
    final month = localDate.month.toString().padLeft(2, '0');

    final docId = (id ?? generateUuidV4()).trim();
    if (docId.isEmpty || _invalidIdChars.hasMatch(docId)) {
      throw ArgumentError.value(id, 'id', 'Invalid document identifier.');
    }

    final cleanExt = extension.trim().replaceFirst(RegExp(r'^\.+'), '');
    if (cleanExt.isEmpty || _invalidIdChars.hasMatch(cleanExt)) {
      throw ArgumentError.value(
        extension,
        'extension',
        'Invalid document file extension.',
      );
    }

    return p.posix.join(documentsFolderName, year, month, '$docId.$cleanExt');
  }

  /// Resolves a stored POSIX relative path (e.g. `documents/2026/12/<uuid>.jpg`)
  /// into a safe platform-native path inside [rootPath].
  ///
  /// Rejects absolute paths, backslashes, `..` traversal segments, and paths
  /// outside `documents/` to uphold ADR-005 safety invariants.
  String resolveRelativeDocumentPath(String relativePath) {
    final trimmed = relativePath.trim();
    if (trimmed.isEmpty ||
        trimmed.contains('\\') ||
        p.posix.isAbsolute(trimmed) ||
        p.windows.isAbsolute(trimmed)) {
      throw ArgumentError.value(
        relativePath,
        'relativePath',
        'Document path must be a relative POSIX path inside documents/.',
      );
    }

    final segments = p.posix.split(trimmed);
    if (segments.length < 2 ||
        segments.first != documentsFolderName ||
        segments.any((s) => s.isEmpty || s == '.' || s == '..')) {
      throw ArgumentError.value(
        relativePath,
        'relativePath',
        'Document path escapes documents/ directory.',
      );
    }

    return p.joinAll(<String>[rootPath, ...segments]);
  }
}
