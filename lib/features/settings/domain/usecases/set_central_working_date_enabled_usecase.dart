import '../repositories/settings_repository.dart';

/// Persists whether the central working-date card is shown on the Home screen.
class SetCentralWorkingDateEnabledUseCase {
  const SetCentralWorkingDateEnabledUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(bool enabled) {
    return _repository.setEnableCentralWorkingDate(enabled);
  }
}
