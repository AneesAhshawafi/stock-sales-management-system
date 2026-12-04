import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../repositories/settings_repository.dart';

/// Enables or disables a local user, preventing disabling the currently active
/// user.
class ToggleUserActiveUseCase {
  const ToggleUserActiveUseCase(this._repository);

  final SettingsRepository _repository;

  Future<LocalUser> call({required int userId, required bool isActive}) async {
    final user = await _repository.getUserById(userId);
    if (user == null) {
      throw const NotFoundFailure();
    }

    if (!isActive) {
      final settings = await _repository.getAppSettings();
      if (settings.activeUserId == userId) {
        throw const ValidationFailure(
          message: 'لا يمكن تعطيل المستخدم النشط حالياً.',
        );
      }
    }

    return _repository.setUserActive(userId: userId, isActive: isActive);
  }
}
