import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/inventory_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/warehouse.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';

/// Combined UI state for [SettingsScreen].
class SettingsViewState {
  const SettingsViewState({
    required this.settings,
    required this.users,
    this.warehouses = const <Warehouse>[],
  });

  final AppSettingsState settings;
  final List<LocalUser> users;
  final List<Warehouse> warehouses;
}

/// Manages loading and mutating local users, warehouses, and application
/// settings.
class SettingsController extends AsyncNotifier<SettingsViewState> {
  @override
  Future<SettingsViewState> build() {
    ref.watch(warehousesVersionProvider);
    return _load();
  }

  Future<SettingsViewState> _load() async {
    final getSettings = await ref.read(getAppSettingsUseCaseProvider.future);
    final getUsers = await ref.read(getUsersUseCaseProvider.future);
    final getWarehouses = await ref.read(getWarehousesUseCaseProvider.future);
    final settings = await getSettings();
    final users = await getUsers();
    final warehouses = await getWarehouses(isActive: true);
    return SettingsViewState(
      settings: settings,
      users: users,
      warehouses: warehouses,
    );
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

  Future<String?> createWarehouse(String name) async {
    try {
      final useCase = await ref.read(createWarehouseUseCaseProvider.future);
      await useCase(name);
      state = AsyncData(await _load());
      ref.read(warehousesVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> renameWarehouse({
    required int warehouseId,
    required String name,
  }) async {
    try {
      final useCase = await ref.read(renameWarehouseUseCaseProvider.future);
      await useCase(warehouseId: warehouseId, rawName: name);
      state = AsyncData(await _load());
      ref.read(warehousesVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setSalesWarehouse(int warehouseId) async {
    try {
      final useCase = await ref.read(setSalesWarehouseUseCaseProvider.future);
      await useCase(warehouseId);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setEnableCentralWorkingDate(bool enabled) async {
    try {
      final useCase = await ref.read(
        setCentralWorkingDateEnabledUseCaseProvider.future,
      );
      await useCase(enabled);
      if (!enabled) {
        ref.read(centralWorkingDateProvider.notifier).resetToToday();
      }
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setEnableOperationDateReminder(bool enabled) async {
    try {
      final useCase = await ref.read(
        setOperationDateReminderEnabledUseCaseProvider.future,
      );
      await useCase(enabled);
      state = AsyncData(await _load());
      ref.read(settingsVersionProvider.notifier).bump();
      return null;
    } on AppFailure catch (failure) {
      return failure.message;
    } catch (_) {
      return AppErrorMessages.unexpected;
    }
  }

  Future<String?> setEnableLowStockAlerts(bool enabled) async {
    try {
      final useCase = await ref.read(
        setLowStockAlertsEnabledUseCaseProvider.future,
      );
      await useCase(enabled);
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
