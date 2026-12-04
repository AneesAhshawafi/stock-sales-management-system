import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../repositories/settings_repository.dart';

/// Renames an existing local user after validating a non-empty display name.
class RenameUserUseCase {
  const RenameUserUseCase(this._repository);

  final SettingsRepository _repository;

  Future<LocalUser> call({
    required int userId,
    required String displayName,
  }) async {
    if (userId <= 0) {
      throw const NotFoundFailure();
    }
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(message: 'أدخل اسم المستخدم.');
    }
    return _repository.renameUser(userId: userId, displayName: trimmed);
  }
}
