import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import '../../domain/entities/backup_result.dart';
import '../../domain/repositories/saf_backup_gateway.dart';

/// [SafBackupGateway] backed by `file_picker` (`^13.4.1`) for Android SAF
/// export/import dialogs.
class FilePickerSafGateway implements SafBackupGateway {
  const FilePickerSafGateway();

  @override
  Future<String?> saveBackupBytes({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: 'حفظ النسخة الاحتياطية',
    );
    return uri?.toString();
  }

  @override
  Future<PickedBackupFile?> pickBackupFileBytes() async {
    final picked = await FilePicker.pickFile(
      type: FileType.any,
      dialogTitle: 'اختيار ملف النسخة الاحتياطية',
    );
    if (picked == null) {
      return null;
    }
    final bytes = await picked.readAsBytes();
    return PickedBackupFile(fileName: picked.name, bytes: bytes);
  }
}
