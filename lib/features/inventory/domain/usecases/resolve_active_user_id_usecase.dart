import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../repositories/inventory_repository.dart';

/// Resolves the acting local user ID, reading `app_settings.active_user_id`
/// with a fallback to `1` (`LocalUser.defaultPrimaryUserId`).
class ResolveActiveUserIdUseCase {
  const ResolveActiveUserIdUseCase(this._repository);

  final InventoryRepository _repository;

  Future<int> call({int? createdByUserId, TransactionContext? tx}) async {
    if (createdByUserId != null) {
      if (createdByUserId <= 0) {
        throw const ValidationFailure(
          message: 'معرّف المستخدم غير صالح.',
          code: 'invalid_user_id',
        );
      }
      return createdByUserId;
    }
    return _repository.resolveActiveUserId(tx: tx);
  }
}
