import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../repositories/settings_repository.dart';

/// Creates a new active local user after validating the display name.
class CreateUserUseCase {
  const CreateUserUseCase(this._repository);

  final SettingsRepository _repository;

  Future<LocalUser> call(String displayName) {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'أدخل اسم المستخدم.');
    }
    return _repository.createUser(trimmed);
  }
}
