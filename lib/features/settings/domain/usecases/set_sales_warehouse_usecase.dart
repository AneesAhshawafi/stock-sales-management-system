import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../repositories/settings_repository.dart';

/// Persists which warehouse is linked to the Sales module.
class SetSalesWarehouseUseCase {
  const SetSalesWarehouseUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(int warehouseId) async {
    if (warehouseId <= 0) {
      throw const NotFoundFailure();
    }
    final existsAndActive = await _repository.isActiveWarehouseExists(
      warehouseId,
    );
    if (!existsAndActive) {
      throw const NotFoundFailure(message: 'المخزن المحدد غير موجود أو معطل.');
    }
    await _repository.setSalesWarehouseId(warehouseId);
  }
}
