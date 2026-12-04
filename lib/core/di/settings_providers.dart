import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/settings/data/datasources/settings_dao.dart';
import '../../features/settings/data/repositories/settings_repository_impl.dart';
import '../../features/settings/domain/repositories/settings_repository.dart';
import '../../features/settings/domain/usecases/complete_onboarding_usecase.dart';
import '../../features/settings/domain/usecases/create_user_usecase.dart';
import '../../features/settings/domain/usecases/delete_user_usecase.dart';
import '../../features/settings/domain/usecases/get_app_settings_usecase.dart';
import '../../features/settings/domain/usecases/get_users_usecase.dart';
import '../../features/settings/domain/usecases/rename_user_usecase.dart';
import '../../features/settings/domain/usecases/set_active_user_usecase.dart';
import '../../features/settings/domain/usecases/set_require_receipt_document_usecase.dart';
import '../../features/settings/domain/usecases/toggle_user_active_usecase.dart';
import 'core_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [SettingsDao] backed by [appDatabaseProvider].
final settingsDaoProvider = FutureProvider<SettingsDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return SettingsDao(db);
}, retry: _noRetry);

/// Provides the SQLite-backed [SettingsRepository].
final settingsRepositoryProvider = FutureProvider<SettingsRepository>((
  ref,
) async {
  final dao = await ref.watch(settingsDaoProvider.future);
  return SettingsRepositoryImpl(dao: dao);
}, retry: _noRetry);

/// Provides [GetUsersUseCase].
final getUsersUseCaseProvider = FutureProvider<GetUsersUseCase>((ref) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return GetUsersUseCase(repository);
}, retry: _noRetry);

/// Provides [CreateUserUseCase].
final createUserUseCaseProvider = FutureProvider<CreateUserUseCase>((
  ref,
) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return CreateUserUseCase(repository);
}, retry: _noRetry);

/// Provides [RenameUserUseCase].
final renameUserUseCaseProvider = FutureProvider<RenameUserUseCase>((
  ref,
) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return RenameUserUseCase(repository);
}, retry: _noRetry);

/// Provides [SetActiveUserUseCase].
final setActiveUserUseCaseProvider = FutureProvider<SetActiveUserUseCase>((
  ref,
) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return SetActiveUserUseCase(repository);
}, retry: _noRetry);

/// Provides [ToggleUserActiveUseCase].
final toggleUserActiveUseCaseProvider = FutureProvider<ToggleUserActiveUseCase>(
  (ref) async {
    final repository = await ref.watch(settingsRepositoryProvider.future);
    return ToggleUserActiveUseCase(repository);
  },
  retry: _noRetry,
);

/// Provides [DeleteUserUseCase].
final deleteUserUseCaseProvider = FutureProvider<DeleteUserUseCase>((
  ref,
) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return DeleteUserUseCase(repository);
}, retry: _noRetry);

/// Provides [GetAppSettingsUseCase].
final getAppSettingsUseCaseProvider = FutureProvider<GetAppSettingsUseCase>((
  ref,
) async {
  final repository = await ref.watch(settingsRepositoryProvider.future);
  return GetAppSettingsUseCase(repository);
}, retry: _noRetry);

/// Provides [SetRequireReceiptDocumentUseCase].
final setRequireReceiptDocumentUseCaseProvider =
    FutureProvider<SetRequireReceiptDocumentUseCase>((ref) async {
      final repository = await ref.watch(settingsRepositoryProvider.future);
      return SetRequireReceiptDocumentUseCase(repository);
    }, retry: _noRetry);

/// Provides [CompleteOnboardingUseCase].
final completeOnboardingUseCaseProvider =
    FutureProvider<CompleteOnboardingUseCase>((ref) async {
      final repository = await ref.watch(settingsRepositoryProvider.future);
      return CompleteOnboardingUseCase(repository);
    }, retry: _noRetry);

/// Resolves whether the first-launch onboarding has been completed.
final onboardingCompletedProvider = FutureProvider<bool>((ref) async {
  ref.watch(settingsVersionProvider);
  final getSettings = await ref.watch(getAppSettingsUseCaseProvider.future);
  final state = await getSettings();
  return state.onboardingCompleted;
}, retry: _noRetry);
