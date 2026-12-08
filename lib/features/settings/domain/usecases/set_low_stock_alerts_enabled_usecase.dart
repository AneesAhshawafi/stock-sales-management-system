import '../repositories/settings_repository.dart';

/// Persists whether low-stock alerts are enabled across Home and Inventory.
class SetLowStockAlertsEnabledUseCase {
  const SetLowStockAlertsEnabledUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(bool enabled) {
    return _repository.setEnableLowStockAlerts(enabled);
  }
}
