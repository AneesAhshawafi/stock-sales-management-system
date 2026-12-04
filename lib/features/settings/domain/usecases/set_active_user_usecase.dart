import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../repositories/settings_repository.dart';

/// Switches the active local operator recorded as `created_by` on new entries.
class SetActiveUserUseCase {
  const SetActiveUserUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(int userId) async {
    final user = await _repository.getUserById(userId);
    if (user == null) {
      throw const NotFoundFailure();
    }
    if (!user.isActive) {
      throw const InactiveEntityFailure();
    }
    await _repository.setActiveUserId(userId);
  }
}
