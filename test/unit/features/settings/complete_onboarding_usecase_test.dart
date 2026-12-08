import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';
import 'package:stock_sales_management_system/features/settings/domain/usecases/complete_onboarding_usecase.dart';

class _FakeSettingsRepository implements SettingsRepository {
  LocalUser activeUser = const LocalUser(
    id: 1,
    displayName: LocalUser.defaultPrimaryDisplayName,
    isActive: true,
  );
  bool onboardingCompleted = false;

  @override
  Future<AppSettingsState> getAppSettings() async {
    return AppSettingsState(
      activeUserId: activeUser.id,
      requireReceiptDocument: false,
      currency: 'YER',
      schemaVersion: 1,
      onboardingCompleted: onboardingCompleted,
    );
  }

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) async {
    activeUser = activeUser.copyWith(displayName: displayName);
    return activeUser;
  }

  @override
  Future<void> setOnboardingCompleted(bool completed) async {
    onboardingCompleted = completed;
  }

  @override
  Future<LocalUser> createUser(String displayName) =>
      throw UnimplementedError();

  @override
  Future<void> deleteUser(int userId) => throw UnimplementedError();

  @override
  Future<LocalUser?> getUserById(int userId) => throw UnimplementedError();

  @override
  Future<List<LocalUser>> getUsers() => throw UnimplementedError();

  @override
  Future<bool> hasLedgerReferences(int userId) => throw UnimplementedError();

  @override
  Future<void> setActiveUserId(int userId) => throw UnimplementedError();

  @override
  Future<void> setRequireReceiptDocument(bool required) =>
      throw UnimplementedError();

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) => throw UnimplementedError();

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) =>
      throw UnimplementedError();

  @override
  Future<void> setSalesWarehouseId(int warehouseId) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) =>
      throw UnimplementedError();
}

void main() {
  group('CompleteOnboardingUseCase', () {
    test('rejects empty or whitespace-only display name', () async {
      final repo = _FakeSettingsRepository();
      final useCase = CompleteOnboardingUseCase(repo);

      await expectLater(() => useCase(''), throwsA(isA<ValidationFailure>()));
      await expectLater(
        () => useCase('   \t\n  '),
        throwsA(isA<ValidationFailure>()),
      );
      expect(repo.onboardingCompleted, isFalse);
      expect(repo.activeUser.displayName, LocalUser.defaultPrimaryDisplayName);
    });

    test(
      'trims name, renames active user, and marks onboarding completed',
      () async {
        final repo = _FakeSettingsRepository();
        final useCase = CompleteOnboardingUseCase(repo);

        final updated = await useCase('  أحمد محمد  ');

        expect(updated.displayName, 'أحمد محمد');
        expect(repo.activeUser.displayName, 'أحمد محمد');
        expect(repo.onboardingCompleted, isTrue);
      },
    );
  });
}
