import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';

/// Combined UI state for [SettingsScreen].
class SettingsViewState {
  const SettingsViewState({required this.settings, required this.users});

  final AppSettingsState settings;
  final List<LocalUser> users;
}

/// Manages loading and mutating local users and application settings.
class SettingsController extends AsyncNotifier<SettingsViewState> {
  @override
  Future<SettingsViewState> build() => _load();

  Future<SettingsViewState> _load() async {
    final getSettings = await ref.read(getAppSettingsUseCaseProvider.future);
    final getUsers = await ref.read(getUsersUseCaseProvider.future);
    final settings = await getSettings();
    final users = await getUsers();
    return SettingsViewState(settings: settings, users: users);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }

  Future<String?> createUser(String displayName) async {
    try {
      final useCase = await ref.read(createUserUseCaseProvider.future);
      await useCase(displayName);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> renameUser({
    required int userId,
    required String displayName,
  }) async {
    try {
      final useCase = await ref.read(renameUserUseCaseProvider.future);
      await useCase(userId: userId, displayName: displayName);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setActiveUser(int userId) async {
    try {
      final useCase = await ref.read(setActiveUserUseCaseProvider.future);
      await useCase(userId);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> toggleUserActive({
    required int userId,
    required bool isActive,
  }) async {
    try {
      final useCase = await ref.read(toggleUserActiveUseCaseProvider.future);
      await useCase(userId: userId, isActive: isActive);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> deleteUser(int userId) async {
    try {
      final useCase = await ref.read(deleteUserUseCaseProvider.future);
      await useCase(userId);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setRequireReceiptDocument(bool required) async {
    try {
      final useCase = await ref.read(
        setRequireReceiptDocumentUseCaseProvider.future,
      );
      await useCase(required);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }
}

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, SettingsViewState>(
      SettingsController.new,
    );
