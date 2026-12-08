import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/create_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/delete_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_app_settings_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/get_users_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_active_user_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_central_working_date_enabled_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_operation_date_reminder_enabled_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_require_receipt_document_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/set_sales_warehouse_usecase.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/toggle_user_active_usecase.dart';

class _InMemorySettingsRepository implements SettingsRepository {
  final Set<int> activeWarehouseIds = <int>{1};
  final Map<int, LocalUser> users = <int, LocalUser>{
    1: const LocalUser(
      id: 1,
      displayName: LocalUser.defaultPrimaryDisplayName,
      isActive: true,
    ),
  };
  final Set<int> referencedUserIds = <int>{};
  int _nextId = 2;
  AppSettingsState settings = const AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 1,
  );

  @override
  Future<LocalUser> createUser(String displayName) async {
    final user = LocalUser(
      id: _nextId++,
      displayName: displayName,
      isActive: true,
    );
    users[user.id] = user;
    return user;
  }

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    final existing = users[userId]!;
    final updated = existing.copyWith(displayName: displayName);
    users[userId] = updated;
    return updated;
  }

  @override
  Future<void> deleteUser(int userId) async {
    users.remove(userId);
  }

  @override
  Future<AppSettingsState> getAppSettings() async => settings;

  @override
  Future<LocalUser?> getUserById(int userId) async => users[userId];

  @override
  Future<List<LocalUser>> getUsers() async => users.values.toList();

  @override
  Future<bool> hasLedgerReferences(int userId) async =>
      referencedUserIds.contains(userId);

  @override
  Future<void> setActiveUserId(int userId) async {
    settings = settings.copyWith(activeUserId: userId);
  }

  @override
  Future<void> setRequireReceiptDocument(bool required) async {
    settings = settings.copyWith(requireReceiptDocument: required);
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    settings = settings.copyWith(onboardingCompleted: completed);
  }

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) async =>
      activeWarehouseIds.contains(warehouseId);

  @override
  Future<void> setSalesWarehouseId(int warehouseId) async {
    settings = settings.copyWith(salesWarehouseId: warehouseId);
  }

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) async {
    settings = settings.copyWith(enableCentralWorkingDate: enabled);
  }

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) async {
    settings = settings.copyWith(enableOperationDateReminder: enabled);
  }

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) async {
    settings = settings.copyWith(enableLowStockAlerts: enabled);
  }

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) async {
    final existing = users[userId]!;
    final updated = existing.copyWith(isActive: isActive);
    users[userId] = updated;
    return updated;
  }
}

void main() {
  late _InMemorySettingsRepository repo;
  late GetUsersUseCase getUsers;
  late CreateUserUseCase createUser;
  late SetActiveUserUseCase setActiveUser;
  late ToggleUserActiveUseCase toggleUserActive;
  late DeleteUserUseCase deleteUser;
  late GetAppSettingsUseCase getAppSettings;
  late SetRequireReceiptDocumentUseCase setRequireReceiptDocument;

  setUp(() {
    repo = _InMemorySettingsRepository();
    getUsers = GetUsersUseCase(repo);
    createUser = CreateUserUseCase(repo);
    setActiveUser = SetActiveUserUseCase(repo);
    toggleUserActive = ToggleUserActiveUseCase(repo);
    deleteUser = DeleteUserUseCase(repo);
    getAppSettings = GetAppSettingsUseCase(repo);
    setRequireReceiptDocument = SetRequireReceiptDocumentUseCase(repo);
  });

  test('CreateUserUseCase trims name and rejects blank input', () async {
    await expectLater(
      () => createUser('   '),
      throwsA(isA<ValidationFailure>()),
    );

    final created = await createUser('  أمين المخزن  ');
    expect(created.displayName, 'أمين المخزن');
    expect(created.isActive, isTrue);
    expect((await getUsers()).length, 2);
  });

  test('SetActiveUserUseCase rejects missing or inactive users', () async {
    await expectLater(() => setActiveUser(99), throwsA(isA<NotFoundFailure>()));

    final second = await createUser('بائع');
    await toggleUserActive(userId: second.id, isActive: false);

    await expectLater(
      () => setActiveUser(second.id),
      throwsA(isA<InactiveEntityFailure>()),
    );

    await toggleUserActive(userId: second.id, isActive: true);
    await setActiveUser(second.id);
    expect((await getAppSettings()).activeUserId, second.id);
  });

  test('ToggleUserActiveUseCase prevents disabling active user', () async {
    await expectLater(
      () => toggleUserActive(userId: 1, isActive: false),
      throwsA(isA<ValidationFailure>()),
    );
  });

  test('DeleteUserUseCase blocks active or ledger-referenced users', () async {
    await expectLater(() => deleteUser(1), throwsA(isA<ValidationFailure>()));

    final second = await createUser('محاسب');
    repo.referencedUserIds.add(second.id);
    await expectLater(
      () => deleteUser(second.id),
      throwsA(isA<CannotDeleteReferencedRecordFailure>()),
    );

    repo.referencedUserIds.remove(second.id);
    await deleteUser(second.id);
    expect((await getUsers()).any((u) => u.id == second.id), isFalse);
  });

  test('SetRequireReceiptDocumentUseCase updates app settings', () async {
    expect((await getAppSettings()).requireReceiptDocument, isFalse);
    await setRequireReceiptDocument(true);
    expect((await getAppSettings()).requireReceiptDocument, isTrue);
  });

  test(
    'SetSalesWarehouseUseCase validates active warehouse and updates setting',
    () async {
      final setSalesWarehouse = SetSalesWarehouseUseCase(repo);
      await expectLater(
        () => setSalesWarehouse(0),
        throwsA(isA<NotFoundFailure>()),
      );
      await expectLater(
        () => setSalesWarehouse(2),
        throwsA(isA<NotFoundFailure>()),
      );
      repo.activeWarehouseIds.add(2);
      await setSalesWarehouse(2);
      expect((await getAppSettings()).salesWarehouseId, 2);
    },
  );

  test(
    'central working date and operation reminder toggles persist in settings',
    () async {
      final setCentral = SetCentralWorkingDateEnabledUseCase(repo);
      final setReminder = SetOperationDateReminderEnabledUseCase(repo);

      expect((await getAppSettings()).enableCentralWorkingDate, isTrue);
      expect((await getAppSettings()).enableOperationDateReminder, isTrue);

      await setCentral(false);
      await setReminder(false);

      final updated = await getAppSettings();
      expect(updated.enableCentralWorkingDate, isFalse);
      expect(updated.enableOperationDateReminder, isFalse);
    },
  );
}
