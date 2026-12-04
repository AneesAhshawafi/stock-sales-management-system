import '../entities/app_settings_state.dart';
import '../repositories/settings_repository.dart';

/// Reads the current [AppSettingsState].
class GetAppSettingsUseCase {
  const GetAppSettingsUseCase(this._repository);

  final SettingsRepository _repository;

  Future<AppSettingsState> call() => _repository.getAppSettings();
}
