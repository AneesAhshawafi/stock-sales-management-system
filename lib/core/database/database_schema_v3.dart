import 'package:sqflite/sqflite.dart';

import 'database_schema_v1.dart';
import 'database_schema_v2.dart';

/// SQLite schema v3 and transactional `v2 -> v3` migration.
///
/// Introduces product variants ("sub-products"):
/// - `products.parent_product_id` (nullable, one level only) pointing to the
///   parent (general) product whose stock is consumed when the variant is sold.
abstract final class DatabaseSchemaV3 {
  static const int version = 3;

  /// Default transactional `onUpgrade` handler used by [AppDatabase].
  static Future<void> upgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    await DatabaseSchemaV2.upgrade(db, oldVersion, newVersion);
    if (oldVersion < 3 && newVersion >= 3) {
      await migrateV2ToV3(db);
    }
  }

  /// Adds the nullable `parent_product_id` column and its index.
  static Future<void> migrateV2ToV3(Database db) async {
    await db.execute(
      'ALTER TABLE ${DbTables.products} ADD COLUMN parent_product_id '
      'INTEGER REFERENCES ${DbTables.products}(id) ON DELETE RESTRICT;',
    );
    await db.execute(
      'CREATE INDEX idx_products_parent_product_id '
      'ON ${DbTables.products} (parent_product_id);',
    );
  }
}
