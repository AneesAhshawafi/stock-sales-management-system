import 'dart:typed_data';

import '../entities/backup_result.dart';

/// Abstraction over Android Storage Access Framework (SAF) file export/import
/// so tests can inject an in-memory fake without platform channels.
abstract interface class SafBackupGateway {
  /// Prompts the user to save [bytes] under [fileName] and returns the saved
  /// URI string, or `null` if cancelled.
  Future<String?> saveBackupBytes({
    required String fileName,
    required Uint8List bytes,
  });

  /// Prompts the user to pick a `.ssmsbackup` file and returns its bytes, or
  /// `null` if cancelled.
  Future<PickedBackupFile?> pickBackupFileBytes();
}
