import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/backup_restore_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_preview_summary.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_result.dart';
import 'package:stock_sales_management_system/features/settings/presentation/controllers/settings_controller.dart';

/// UI state for [BackupRestoreScreen].
class BackupRestoreViewState {
  const BackupRestoreViewState({
    this.lastBackupAt,
    this.isBusy = false,
    this.errorMessage,
    this.successMessage,
    this.lastCreatedBackup,
    this.lastRestoredSummary,
  });

  final DateTime? lastBackupAt;
  final bool isBusy;
  final String? errorMessage;
  final String? successMessage;
  final BackupResult? lastCreatedBackup;
  final BackupPreviewSummary? lastRestoredSummary;

  BackupRestoreViewState copyWith({
    DateTime? lastBackupAt,
    bool? isBusy,
    String? errorMessage,
    String? successMessage,
    BackupResult? lastCreatedBackup,
    BackupPreviewSummary? lastRestoredSummary,
    bool clearError = false,
    bool clearSuccess = false,
  }) {
    return BackupRestoreViewState(
      lastBackupAt: lastBackupAt ?? this.lastBackupAt,
      isBusy: isBusy ?? this.isBusy,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      successMessage: clearSuccess
          ? null
          : (successMessage ?? this.successMessage),
      lastCreatedBackup: lastCreatedBackup ?? this.lastCreatedBackup,
      lastRestoredSummary: lastRestoredSummary ?? this.lastRestoredSummary,
    );
  }
}

/// Coordinates SAF backup export, staged inspection, and confirmed restore.
class BackupRestoreController extends AsyncNotifier<BackupRestoreViewState> {
  @override
  Future<BackupRestoreViewState> build() async {
    final getSettings = await ref.read(getAppSettingsUseCaseProvider.future);
    final settings = await getSettings();
    return BackupRestoreViewState(lastBackupAt: settings.lastBackupAt);
  }

  Future<void> createBackup() async {
    final current = state.value ?? const BackupRestoreViewState();
    state = AsyncData(
      current.copyWith(isBusy: true, clearError: true, clearSuccess: true),
    );

    try {
      final useCase = await ref.read(createBackupUseCaseProvider.future);
      final result = await useCase();
      if (result == null) {
        state = AsyncData(current.copyWith(isBusy: false));
        return;
      }

      ref.invalidate(settingsControllerProvider);
      state = AsyncData(
        current.copyWith(
          isBusy: false,
          lastBackupAt: result.createdAt,
          lastCreatedBackup: result,
          successMessage:
              'تم إنشاء النسخة الاحتياطية (${result.fileName}) بنجاح.',
        ),
      );
    } on AppFailure catch (failure) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: failure.message),
      );
    } catch (_) {
      state = AsyncData(
        current.copyWith(
          isBusy: false,
          errorMessage: AppErrorMessages.unexpected,
        ),
      );
    }
  }

  /// Picks and verifies a backup archive in staging, returning its
  /// [StagedBackupInspection] so the UI can show a confirmation dialog.
  Future<StagedBackupInspection?> pickAndInspectBackup() async {
    final current = state.value ?? const BackupRestoreViewState();
    state = AsyncData(
      current.copyWith(isBusy: true, clearError: true, clearSuccess: true),
    );

    try {
      final useCase = await ref.read(inspectBackupUseCaseProvider.future);
      final inspection = await useCase.pickAndInspect();
      state = AsyncData(current.copyWith(isBusy: false));
      return inspection;
    } on AppFailure catch (failure) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: failure.message),
      );
      return null;
    } catch (_) {
      state = AsyncData(
        current.copyWith(
          isBusy: false,
          errorMessage: AppErrorMessages.corruptedBackup,
        ),
      );
      return null;
    }
  }

  /// Executes confirmed staged verify-before-swap restore.
  Future<void> confirmRestore(StagedBackupInspection inspection) async {
    final current = state.value ?? const BackupRestoreViewState();
    state = AsyncData(
      current.copyWith(isBusy: true, clearError: true, clearSuccess: true),
    );

    try {
      final restoreUseCase = await ref.read(
        restoreBackupUseCaseProvider.future,
      );
      final summary = await restoreUseCase(
        inspection.archiveBytes,
        fileName: inspection.summary.fileName,
      );

      final getSettings = await ref.read(getAppSettingsUseCaseProvider.future);
      final refreshedSettings = await getSettings();
      ref.invalidate(settingsControllerProvider);

      state = AsyncData(
        current.copyWith(
          isBusy: false,
          lastBackupAt: refreshedSettings.lastBackupAt,
          lastRestoredSummary: summary,
          successMessage: 'تمت استعادة النسخة الاحتياطية بنجاح.',
        ),
      );
    } on AppFailure catch (failure) {
      state = AsyncData(
        current.copyWith(isBusy: false, errorMessage: failure.message),
      );
    } catch (_) {
      state = AsyncData(
        current.copyWith(
          isBusy: false,
          errorMessage: AppErrorMessages.corruptedBackup,
        ),
      );
    }
  }
}

final backupRestoreControllerProvider =
    AsyncNotifierProvider<BackupRestoreController, BackupRestoreViewState>(
      BackupRestoreController.new,
    );
