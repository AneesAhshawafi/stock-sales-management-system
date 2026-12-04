/// Route paths and names for the `products_units` feature.
abstract final class ProductsUnitsRoutes {
  static const String products = '/products';
  static const String newProduct = '/products/new';
  static const String editProductPattern = '/products/:id/edit';
  static const String units = '/units';

  static const String newProductName = 'product-new';
  static const String editProductName = 'product-edit';

  static String editProduct(int id) => '/products/$id/edit';
}
