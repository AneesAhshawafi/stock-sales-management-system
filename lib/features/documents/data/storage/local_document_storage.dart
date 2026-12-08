import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';

import '../../domain/services/document_storage_contract.dart';
import 'document_temp_directory_provider.dart';

/// Local disk implementation of [DocumentStorageContract] storing staged drafts
/// in an isolated temporary directory and committed documents under
/// `<appRoot>/documents/YYYY/MM/<uuid>.jpg`.
class LocalDocumentStorage implements DocumentStorageContract {
  LocalDocumentStorage({
    required this._appPaths,
    required this._tempDirectoryProvider,
    this._clock = const SystemClock(),
  });

  static const String stagingFolderName = 'ssms_doc_staging';
  static final RegExp _invalidExtPattern = RegExp(r'[\\/\s]|\.\.');

  final AppPaths _appPaths;
  final DocumentTempDirectoryProvider _tempDirectoryProvider;
  final Clock _clock;

  Future<Directory> _resolveStagingDir() async {
    final base = await _tempDirectoryProvider.getTempDirectory();
    final stagingDir = Directory(p.join(base.path, stagingFolderName));
    if (!stagingDir.existsSync()) {
      await stagingDir.create(recursive: true);
    }
    return stagingDir;
  }

  @override
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    if (bytes.isEmpty) {
      throw const DocumentStorageFailure(cause: 'Cannot stage empty bytes.');
    }

    final cleanExt = extension.trim().replaceFirst(RegExp(r'^\.+'), '');
    if (cleanExt.isEmpty || _invalidExtPattern.hasMatch(cleanExt)) {
      throw const DocumentStorageFailure(cause: 'Invalid temporary extension.');
    }

    try {
      final stagingDir = await _resolveStagingDir();
      final fileName = '${AppPaths.generateUuidV4()}.$cleanExt';
      final targetPath = p.normalize(p.join(stagingDir.path, fileName));
      final partPath = '$targetPath.part';

      final partFile = File(partPath);
      await partFile.writeAsBytes(bytes, flush: true);
      await partFile.rename(targetPath);
      return targetPath;
    } on AppFailure {
      rethrow;
    } catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
  }

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) {
    return _appPaths.buildRelativeDocumentPath(
      date: createdAt ?? _clock.now(),
      extension: 'jpg',
    );
  }

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    final trimmedTemp = tempFilePath.trim();
    if (trimmedTemp.isEmpty) {
      throw const DocumentStorageFailure(cause: 'Missing temporary file path.');
    }

    final sourceFile = File(trimmedTemp);
    if (!sourceFile.existsSync()) {
      throw const DocumentStorageFailure(
        cause: 'Temporary staged file does not exist.',
      );
    }

    final Uint8List bytes;
    try {
      bytes = await sourceFile.readAsBytes();
    } catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
    if (bytes.isEmpty) {
      throw const DocumentStorageFailure(
        cause: 'Temporary staged file is empty.',
      );
    }

    final relativePath =
        targetRelativePath ??
        allocateRelativeDocumentPath(createdAt: createdAt);
    final String destPath;
    try {
      destPath = _appPaths.resolveRelativeDocumentPath(relativePath);
    } on ArgumentError catch (error) {
      throw DocumentStorageFailure(cause: error);
    }

    final partFile = File('$destPath.part');
    final destFile = File(destPath);
    final alreadyExisted = destFile.existsSync();

    try {
      await destFile.parent.create(recursive: true);
      await partFile.writeAsBytes(bytes, flush: true);
      await partFile.rename(destPath);

      if (!destFile.existsSync() || destFile.lengthSync() == 0) {
        throw const DocumentStorageFailure(
          cause: 'Committed document verification failed.',
        );
      }
      return relativePath;
    } catch (error) {
      try {
        if (partFile.existsSync()) {
          partFile.deleteSync();
        }
        if (!alreadyExisted && destFile.existsSync()) {
          destFile.deleteSync();
        }
      } catch (_) {
        // Best-effort cleanup of failed partial write.
      }
      if (error is AppFailure) rethrow;
      throw DocumentStorageFailure(cause: error);
    }
  }

  @override
  Future<void> deleteTempDocument(String tempFilePath) async {
    final trimmed = tempFilePath.trim();
    if (trimmed.isEmpty) {
      return;
    }

    final stagingDir = await _resolveStagingDir();
    final stagingRoot = p.normalize(stagingDir.absolute.path);
    final docsRoot = p.normalize(
      Directory(_appPaths.documentsDirectoryPath).absolute.path,
    );
    final targetPath = p.normalize(File(trimmed).absolute.path);

    if (p.equals(docsRoot, targetPath) || p.isWithin(docsRoot, targetPath)) {
      throw const DocumentStorageFailure(
        cause: 'Permanent posted document files cannot be deleted.',
      );
    }
    if (!p.isWithin(stagingRoot, targetPath)) {
      throw const DocumentStorageFailure(
        cause: 'Refused to delete file outside staging directory.',
      );
    }

    final file = File(targetPath);
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (error) {
        throw DocumentStorageFailure(cause: error);
      }
    }
  }

  @override
  Future<void> deleteCommittedDocument(String relativePath) async {
    final trimmed = relativePath.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final String absPath;
    try {
      absPath = _appPaths.resolveRelativeDocumentPath(trimmed);
    } on ArgumentError catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
    final file = File(absPath);
    if (file.existsSync()) {
      try {
        await file.delete();
      } catch (error) {
        throw DocumentStorageFailure(cause: error);
      }
    }
  }

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) async {
    final file = _resolveReadableFile(pathOrRelativePath);
    if (file == null || !file.existsSync()) {
      return null;
    }
    try {
      return await file.readAsBytes();
    } catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
  }

  @override
  Future<bool> documentExists(String pathOrRelativePath) async {
    final file = _resolveReadableFile(pathOrRelativePath);
    if (file == null) {
      return false;
    }
    return file.existsSync();
  }

  @override
  String resolveAbsolutePath(String relativePath) {
    try {
      return _appPaths.resolveRelativeDocumentPath(relativePath);
    } on ArgumentError catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
  }

  File? _resolveReadableFile(String pathOrRelativePath) {
    final trimmed = pathOrRelativePath.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.startsWith('${AppPaths.documentsFolderName}/')) {
      return File(resolveAbsolutePath(trimmed));
    }
    return File(trimmed);
  }
}
