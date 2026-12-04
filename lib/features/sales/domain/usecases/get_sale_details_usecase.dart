import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../entities/sale_details.dart';
import '../repositories/sales_repository.dart';

/// Fetches full details for a single sales invoice by [saleId].
class GetSaleDetailsUseCase {
  const GetSaleDetailsUseCase(this._repository);

  final SalesRepository _repository;

  Future<SaleDetails> call(int saleId) {
    if (saleId <= 0) {
      throw const ValidationFailure(
        message: 'معرّف الفاتورة غير صالح.',
        code: 'invalid_sale_id',
      );
    }
    return _repository.getSaleDetails(saleId);
  }
}
