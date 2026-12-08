/// Route paths and names for the `sales` feature (ready to mount in
/// `lib/core/router/app_router.dart`).
abstract final class SalesRoutes {
  static const String sales = '/sales';
  static const String newSale = '/sales/new';
  static const String saleDetails = '/sales/:id';

  static String saleDetailsLocation(int saleId) => '/sales/$saleId';
  static String saleEditLocation(int saleId) => '/sales/new?editId=$saleId';

  static const String salesName = 'sales';
  static const String newSaleName = 'sales-new';
  static const String saleDetailsName = 'sales-details';
}
