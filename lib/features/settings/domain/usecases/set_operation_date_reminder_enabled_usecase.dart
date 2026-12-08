import '../repositories/settings_repository.dart';

/// Persists whether operation screens display the date reminder banner.
class SetOperationDateReminderEnabledUseCase {
  const SetOperationDateReminderEnabledUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(bool enabled) {
    return _repository.setEnableOperationDateReminder(enabled);
  }
}
