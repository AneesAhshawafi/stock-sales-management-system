import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../repositories/settings_repository.dart';

/// Deletes a local user when not active and not referenced by ledger rows.
class DeleteUserUseCase {
  const DeleteUserUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(int userId) async {
    final user = await _repository.getUserById(userId);
    if (user == null) {
      throw const NotFoundFailure();
    }

    final settings = await _repository.getAppSettings();
    if (settings.activeUserId == userId) {
      throw const ValidationFailure(
        message: 'لا يمكن حذف المستخدم النشط حالياً.',
      );
    }

    final hasRefs = await _repository.hasLedgerReferences(userId);
    if (hasRefs) {
      throw const CannotDeleteReferencedRecordFailure();
    }

    await _repository.deleteUser(userId);
  }
}
