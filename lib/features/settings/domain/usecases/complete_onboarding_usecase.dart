import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../repositories/settings_repository.dart';

/// Saves the initial operator display name on first launch and marks
/// onboarding as completed so the welcome screen is not shown again.
class CompleteOnboardingUseCase {
  const CompleteOnboardingUseCase(this._repository);

  final SettingsRepository _repository;

  Future<LocalUser> call(String displayName) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'أدخل اسم المستخدم.');
    }

    final settings = await _repository.getAppSettings();
    final updated = await _repository.renameUser(
      userId: settings.activeUserId,
      displayName: trimmed,
    );
    await _repository.setOnboardingCompleted(true);
    return updated;
  }
}
