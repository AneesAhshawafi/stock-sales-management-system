import '../entities/sale.dart';
import '../entities/sale_filter.dart';
import '../repositories/sales_repository.dart';

/// Fetches sales invoices filtered by invoice number, date, or status.
class GetSalesUseCase {
  const GetSalesUseCase(this._repository);

  final SalesRepository _repository;

  Future<List<Sale>> call({
    SaleFilter? filter,
    int limit = 50,
    int offset = 0,
  }) {
    return _repository.getSales(filter: filter, limit: limit, offset: offset);
  }
}
