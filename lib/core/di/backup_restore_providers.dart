import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/backup_restore/data/datasources/file_picker_saf_gateway.dart';
import '../../features/backup_restore/data/repositories/backup_repository_impl.dart';
import '../../features/backup_restore/data/services/backup_archive_service.dart';
import '../../features/backup_restore/domain/repositories/backup_repository.dart';
import '../../features/backup_restore/domain/repositories/saf_backup_gateway.dart';
import '../../features/backup_restore/domain/usecases/create_backup_usecase.dart';
import '../../features/backup_restore/domain/usecases/inspect_backup_usecase.dart';
import '../../features/backup_restore/domain/usecases/restore_backup_usecase.dart';
import 'core_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides the SAF file-picker gateway. Override in tests with a fake gateway.
final safBackupGatewayProvider = Provider<SafBackupGateway>(
  (ref) => const FilePickerSafGateway(),
);

/// Provides [BackupArchiveService] for `.ssmsbackup` export and staged restore.
final backupArchiveServiceProvider = FutureProvider<BackupArchiveService>((
  ref,
) async {
  final appDatabase = await ref.watch(appDatabaseProvider.future);
  final appPaths = await ref.watch(appPathsProvider.future);
  final clock = ref.watch(clockProvider);
  return BackupArchiveService(
    appDatabase: appDatabase,
    appPaths: appPaths,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [BackupRepository].
final backupRepositoryProvider = FutureProvider<BackupRepository>((ref) async {
  final archiveService = await ref.watch(backupArchiveServiceProvider.future);
  final safGateway = ref.watch(safBackupGatewayProvider);
  return BackupRepositoryImpl(
    archiveService: archiveService,
    safGateway: safGateway,
  );
}, retry: _noRetry);

/// Provides [CreateBackupUseCase].
final createBackupUseCaseProvider = FutureProvider<CreateBackupUseCase>((
  ref,
) async {
  final repository = await ref.watch(backupRepositoryProvider.future);
  return CreateBackupUseCase(repository);
}, retry: _noRetry);

/// Provides [InspectBackupUseCase].
final inspectBackupUseCaseProvider = FutureProvider<InspectBackupUseCase>((
  ref,
) async {
  final repository = await ref.watch(backupRepositoryProvider.future);
  return InspectBackupUseCase(repository);
}, retry: _noRetry);

/// Provides [RestoreBackupUseCase].
final restoreBackupUseCaseProvider = FutureProvider<RestoreBackupUseCase>((
  ref,
) async {
  final repository = await ref.watch(backupRepositoryProvider.future);
  return RestoreBackupUseCase(repository);
}, retry: _noRetry);
