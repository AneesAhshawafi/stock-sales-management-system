import 'package:stock_sales_management_system/core/domain/local_user.dart';

import '../repositories/settings_repository.dart';

/// Returns all configured local users.
class GetUsersUseCase {
  const GetUsersUseCase(this._repository);

  final SettingsRepository _repository;

  Future<List<LocalUser>> call() => _repository.getUsers();
}
