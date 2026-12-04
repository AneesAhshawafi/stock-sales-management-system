import '../entities/backup_result.dart';
import '../repositories/backup_repository.dart';

/// Creates a `.ssmsbackup` archive and exports it through SAF.
class CreateBackupUseCase {
  const CreateBackupUseCase(this._repository);

  final BackupRepository _repository;

  Future<BackupResult?> call() => _repository.createBackup();
}
