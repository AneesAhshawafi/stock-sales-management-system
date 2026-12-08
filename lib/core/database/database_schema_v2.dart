import 'package:sqflite/sqflite.dart';

import '../domain/iso_date.dart';
import 'database_schema_v1.dart';

/// SQLite schema v2 DDL and transactional `v1 -> v2` migration.
///
/// Introduces:
/// - `warehouses` table seeded with the default primary warehouse (`id = 1`,
///   `'المخزن الرئيسي'`).
/// - `sales.warehouse_id` defaulting to `1`.
/// - `stock_movements.warehouse_id`, `stock_movements.target_warehouse_id`, and
///   `movement_type = 'transfer'`.
/// - Opening balance uniqueness per `(product_id, warehouse_id)` instead of
///   globally per `product_id`.
/// - Non-unique `documents` source indexes to support unlimited attachments per
///   operation.
/// - New `app_settings` keys (`sales_warehouse_id`,
///   `enable_central_working_date`, `enable_operation_date_reminder`).
abstract final class DatabaseSchemaV2 {
  static const int version = 2;
  static const int defaultWarehouseId = 1;
  static const String defaultWarehouseName = 'المخزن الرئيسي';

  /// Default transactional `onUpgrade` handler used by [AppDatabase].
  static Future<void> upgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2 && newVersion >= 2) {
      await migrateV1ToV2(db);
    }
  }

  /// Migrates an existing v1 database (freshly created or upgraded) to v2
  /// without data loss.
  static Future<void> migrateV1ToV2(Database db) async {
    final nowIso = IsoDate.formatTimestamp(DateTime.now());

    // 1. Create `warehouses` table and seed the default primary warehouse.
    await db.execute('''
CREATE TABLE ${DbTables.warehouses} (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL CHECK (length(trim(name)) > 0),
  is_default INTEGER NOT NULL DEFAULT 0 CHECK (is_default IN (0, 1)),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
''');
    await db.execute(
      'CREATE UNIQUE INDEX idx_warehouses_name_unique ON ${DbTables.warehouses} (lower(trim(name)));',
    );
    await db.rawInsert(
      '''
INSERT OR IGNORE INTO ${DbTables.warehouses} (
  id, name, is_default, is_active, created_at, updated_at
) VALUES (?, ?, 1, 1, ?, ?);
''',
      <Object?>[defaultWarehouseId, defaultWarehouseName, nowIso, nowIso],
    );

    // 2. Link `sales` rows to the default warehouse and add index.
    await db.execute('''
ALTER TABLE ${DbTables.sales}
ADD COLUMN warehouse_id INTEGER NOT NULL DEFAULT $defaultWarehouseId
  REFERENCES ${DbTables.warehouses}(id) ON UPDATE RESTRICT ON DELETE RESTRICT;
''');
    await db.execute(
      'CREATE INDEX idx_sales_warehouse_id ON ${DbTables.sales} (warehouse_id);',
    );

    // 3. Drop v1 triggers referencing stock_movements / stock_movement_lines
    //    before table reconstruction so no stale `_v1_old` references remain.
    for (final triggerName in const <String>[
      'trg_stock_movement_lines_zero_qty_insert',
      'trg_stock_movement_lines_zero_qty_update',
      'trg_stock_movements_zero_qty_on_type_change',
      'trg_stock_movement_lines_single_opening_insert',
      'trg_stock_movement_lines_single_opening_update',
      'trg_stock_movements_single_opening_on_post',
    ]) {
      await db.execute('DROP TRIGGER IF EXISTS $triggerName;');
    }

    // 4. Rebuild `stock_movements`, `stock_movement_lines`, and `documents`
    //    to add warehouse columns + `'transfer'` type + unlimited attachments.
    await db.execute(
      'ALTER TABLE ${DbTables.documents} RENAME TO documents_v1_old;',
    );
    await db.execute(
      'ALTER TABLE ${DbTables.stockMovementLines} RENAME TO stock_movement_lines_v1_old;',
    );
    await db.execute(
      'ALTER TABLE ${DbTables.stockMovements} RENAME TO stock_movements_v1_old;',
    );

    await db.execute('''
CREATE TABLE ${DbTables.stockMovements} (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  movement_type TEXT NOT NULL CHECK (
    movement_type IN ('opening', 'receipt', 'issue', 'sale', 'transfer', 'correction')
  ),
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  warehouse_id INTEGER NOT NULL DEFAULT $defaultWarehouseId
    REFERENCES ${DbTables.warehouses}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  target_warehouse_id INTEGER
    REFERENCES ${DbTables.warehouses}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  occurred_at TEXT NOT NULL,
  description TEXT,
  document_number TEXT,
  sale_id INTEGER REFERENCES ${DbTables.sales}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  reversed_id INTEGER REFERENCES ${DbTables.stockMovements}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  created_by INTEGER NOT NULL REFERENCES ${DbTables.users}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  status TEXT NOT NULL CHECK (status IN ('draft', 'posted', 'reversed')),
  created_at TEXT NOT NULL,
  CHECK (reversed_id IS NULL OR reversed_id != id),
  CHECK (
    (movement_type IN ('opening', 'receipt') AND direction = 'in' AND target_warehouse_id IS NULL) OR
    (movement_type IN ('issue', 'sale') AND direction = 'out' AND target_warehouse_id IS NULL) OR
    (movement_type = 'transfer' AND direction = 'out' AND target_warehouse_id IS NOT NULL AND target_warehouse_id != warehouse_id) OR
    (movement_type = 'correction' AND (target_warehouse_id IS NULL OR target_warehouse_id != warehouse_id))
  )
);
''');

    await db.execute('''
INSERT INTO ${DbTables.stockMovements} (
  id,
  movement_type,
  direction,
  warehouse_id,
  target_warehouse_id,
  occurred_at,
  description,
  document_number,
  sale_id,
  reversed_id,
  created_by,
  status,
  created_at
)
SELECT
  id,
  movement_type,
  direction,
  $defaultWarehouseId,
  NULL,
  occurred_at,
  description,
  document_number,
  sale_id,
  reversed_id,
  created_by,
  status,
  created_at
FROM stock_movements_v1_old;
''');

    await db.execute('''
CREATE TABLE ${DbTables.stockMovementLines} (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  movement_id INTEGER NOT NULL REFERENCES ${DbTables.stockMovements}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  product_id INTEGER NOT NULL REFERENCES ${DbTables.products}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  quantity INTEGER NOT NULL CHECK (quantity >= 0),
  line_description TEXT
);
''');

    await db.execute('''
INSERT INTO ${DbTables.stockMovementLines} (
  id,
  movement_id,
  product_id,
  quantity,
  line_description
)
SELECT
  id,
  movement_id,
  product_id,
  quantity,
  line_description
FROM stock_movement_lines_v1_old;
''');

    await db.execute('''
CREATE TABLE ${DbTables.documents} (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  stock_movement_id INTEGER REFERENCES ${DbTables.stockMovements}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  cash_transaction_id INTEGER REFERENCES ${DbTables.cashTransactions}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  sale_id INTEGER REFERENCES ${DbTables.sales}(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  document_type TEXT NOT NULL CHECK (length(trim(document_type)) > 0),
  file_path TEXT NOT NULL CHECK (length(trim(file_path)) > 0),
  original_file_name TEXT,
  created_at TEXT NOT NULL,
  CHECK (
    (CASE WHEN stock_movement_id IS NOT NULL THEN 1 ELSE 0 END) +
    (CASE WHEN cash_transaction_id IS NOT NULL THEN 1 ELSE 0 END) +
    (CASE WHEN sale_id IS NOT NULL THEN 1 ELSE 0 END) = 1
  )
);
''');

    await db.execute('''
INSERT INTO ${DbTables.documents} (
  id,
  stock_movement_id,
  cash_transaction_id,
  sale_id,
  document_type,
  file_path,
  original_file_name,
  created_at
)
SELECT
  id,
  stock_movement_id,
  cash_transaction_id,
  sale_id,
  document_type,
  file_path,
  original_file_name,
  created_at
FROM documents_v1_old;
''');

    await db.execute('DROP TABLE documents_v1_old;');
    await db.execute('DROP TABLE stock_movement_lines_v1_old;');
    await db.execute('DROP TABLE stock_movements_v1_old;');

    // 5. Recreate indexes (non-unique document indexes for unlimited photos).
    for (final sql in const <String>[
      'CREATE UNIQUE INDEX idx_stock_movements_sale_id ON stock_movements (sale_id);',
      'CREATE UNIQUE INDEX idx_stock_movements_reversed_id ON stock_movements (reversed_id);',
      'CREATE INDEX idx_stock_movements_occurred_status ON stock_movements (occurred_at, status);',
      'CREATE INDEX idx_stock_movements_created_by ON stock_movements (created_by);',
      'CREATE INDEX idx_stock_movements_warehouse_status ON stock_movements (warehouse_id, status, occurred_at);',
      'CREATE INDEX idx_stock_movements_target_warehouse ON stock_movements (target_warehouse_id, status, occurred_at);',
      'CREATE INDEX idx_stock_movement_lines_product_movement ON stock_movement_lines (product_id, movement_id);',
      'CREATE INDEX idx_stock_movement_lines_movement_id ON stock_movement_lines (movement_id);',
      'CREATE INDEX idx_documents_stock_movement_id ON documents (stock_movement_id);',
      'CREATE INDEX idx_documents_cash_transaction_id ON documents (cash_transaction_id);',
      'CREATE INDEX idx_documents_sale_id ON documents (sale_id);',
    ]) {
      await db.execute(sql);
    }

    // 6. Recreate stock triggers with per-(product_id, warehouse_id) opening uniqueness.
    for (final sql in _v2StockTriggerStatements) {
      await db.execute(sql);
    }

    // 7. Seed new v2 operational settings.
    await db.execute('''
INSERT OR IGNORE INTO ${DbTables.appSettings} (key, value) VALUES
  ('${AppSettingKeys.salesWarehouseId}', '$defaultWarehouseId'),
  ('${AppSettingKeys.enableCentralWorkingDate}', 'true'),
  ('${AppSettingKeys.enableOperationDateReminder}', 'true'),
  ('${AppSettingKeys.enableLowStockAlerts}', 'true');
''');

    // 8. Verify foreign-key integrity across all tables after migration.
    final fkViolations = await db.rawQuery('PRAGMA foreign_key_check;');
    if (fkViolations.isNotEmpty) {
      throw StateError(
        'Foreign key integrity check failed during v1->v2 migration: $fkViolations',
      );
    }
  }

  static const List<String> _v2StockTriggerStatements = <String>[
    '''
CREATE TRIGGER trg_stock_movement_lines_zero_qty_insert
BEFORE INSERT ON stock_movement_lines
FOR EACH ROW
WHEN NEW.quantity = 0 AND EXISTS (
  SELECT 1 FROM stock_movements m
  WHERE m.id = NEW.movement_id AND m.movement_type != 'opening'
)
BEGIN
  SELECT RAISE(ABORT, 'Only opening stock movements may have zero quantity.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movement_lines_zero_qty_update
BEFORE UPDATE OF movement_id, quantity ON stock_movement_lines
FOR EACH ROW
WHEN NEW.quantity = 0 AND EXISTS (
  SELECT 1 FROM stock_movements m
  WHERE m.id = NEW.movement_id AND m.movement_type != 'opening'
)
BEGIN
  SELECT RAISE(ABORT, 'Only opening stock movements may have zero quantity.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movements_zero_qty_on_type_change
BEFORE UPDATE OF movement_type ON stock_movements
FOR EACH ROW
WHEN NEW.movement_type != 'opening' AND EXISTS (
  SELECT 1 FROM stock_movement_lines l
  WHERE l.movement_id = NEW.id AND l.quantity = 0
)
BEGIN
  SELECT RAISE(ABORT, 'Only opening stock movements may have zero quantity.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movement_lines_single_opening_insert
BEFORE INSERT ON stock_movement_lines
FOR EACH ROW
WHEN EXISTS (
  SELECT 1 FROM stock_movements new_m
  WHERE new_m.id = NEW.movement_id
    AND new_m.movement_type = 'opening'
    AND new_m.status IN ('posted', 'reversed')
) AND EXISTS (
  SELECT 1
  FROM stock_movement_lines l
  INNER JOIN stock_movements m ON m.id = l.movement_id
  INNER JOIN stock_movements new_m ON new_m.id = NEW.movement_id
  WHERE l.product_id = NEW.product_id
    AND m.warehouse_id = new_m.warehouse_id
    AND m.movement_type = 'opening'
    AND m.status IN ('posted', 'reversed')
)
BEGIN
  SELECT RAISE(ABORT, 'Product already has an opening stock balance in this warehouse.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movement_lines_single_opening_update
BEFORE UPDATE OF movement_id, product_id ON stock_movement_lines
FOR EACH ROW
WHEN EXISTS (
  SELECT 1 FROM stock_movements new_m
  WHERE new_m.id = NEW.movement_id
    AND new_m.movement_type = 'opening'
    AND new_m.status IN ('posted', 'reversed')
) AND EXISTS (
  SELECT 1
  FROM stock_movement_lines l
  INNER JOIN stock_movements m ON m.id = l.movement_id
  INNER JOIN stock_movements new_m ON new_m.id = NEW.movement_id
  WHERE l.id != NEW.id
    AND l.product_id = NEW.product_id
    AND m.warehouse_id = new_m.warehouse_id
    AND m.movement_type = 'opening'
    AND m.status IN ('posted', 'reversed')
)
BEGIN
  SELECT RAISE(ABORT, 'Product already has an opening stock balance in this warehouse.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movements_single_opening_on_post
BEFORE UPDATE OF movement_type, status, warehouse_id ON stock_movements
FOR EACH ROW
WHEN NEW.movement_type = 'opening'
  AND NEW.status IN ('posted', 'reversed')
  AND (
    EXISTS (
      SELECT 1
      FROM stock_movement_lines nl
      INNER JOIN stock_movement_lines el ON el.product_id = nl.product_id
      INNER JOIN stock_movements em ON em.id = el.movement_id
      WHERE nl.movement_id = NEW.id
        AND em.id != NEW.id
        AND em.warehouse_id = NEW.warehouse_id
        AND em.movement_type = 'opening'
        AND em.status IN ('posted', 'reversed')
    )
    OR EXISTS (
      SELECT 1
      FROM stock_movement_lines nl
      WHERE nl.movement_id = NEW.id
      GROUP BY nl.product_id
      HAVING COUNT(*) > 1
    )
  )
BEGIN
  SELECT RAISE(ABORT, 'Product already has an opening stock balance in this warehouse.');
END;
''',
  ];
}
