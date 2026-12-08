import 'package:sqflite/sqflite.dart';

/// Canonical table names in SQLite schema.
abstract final class DbTables {
  static const String units = 'units';
  static const String products = 'products';
  static const String users = 'users';
  static const String warehouses = 'warehouses';
  static const String stockMovements = 'stock_movements';
  static const String stockMovementLines = 'stock_movement_lines';
  static const String sales = 'sales';
  static const String saleLines = 'sale_lines';
  static const String cashTransactions = 'cash_transactions';
  static const String documents = 'documents';
  static const String appSettings = 'app_settings';

  /// Tables present in schema v1 (used when inspecting v1 backup archives).
  static const List<String> v1Tables = <String>[
    units,
    products,
    users,
    stockMovements,
    stockMovementLines,
    sales,
    saleLines,
    cashTransactions,
    documents,
    appSettings,
  ];

  static const List<String> all = <String>[...v1Tables, warehouses];
}

/// Canonical `app_settings` keys and initial default values.
abstract final class AppSettingKeys {
  static const String currency = 'currency';
  static const String schemaVersion = 'schema_version';
  static const String activeUserId = 'active_user_id';
  static const String requireReceiptDocument = 'require_receipt_document';
  static const String onboardingCompleted = 'onboarding_completed';
  static const String salesWarehouseId = 'sales_warehouse_id';
  static const String enableCentralWorkingDate = 'enable_central_working_date';
  static const String enableOperationDateReminder =
      'enable_operation_date_reminder';
  static const String enableLowStockAlerts = 'enable_low_stock_alerts';
}

/// SQLite DDL, constraints, indexes, triggers, and initial seed data for
/// schema version 1 (`docs/database_analysis.md`, `ADR-002`, `ADR-003`, `ADR-004`).
///
/// Strictly uses `INTEGER` and `TEXT` columns — zero `REAL` columns anywhere.
abstract final class DatabaseSchemaV1 {
  static const int version = 1;

  static const List<String> tableStatements = <String>[
    '''
CREATE TABLE units (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL CHECK (length(trim(name)) > 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL
);
''',
    '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL CHECK (length(trim(name)) > 0),
  product_type TEXT NOT NULL CHECK (product_type IN ('saleable', 'consumable')),
  unit_id INTEGER NOT NULL REFERENCES units(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  selling_price_minor INTEGER CHECK (selling_price_minor IS NULL OR selling_price_minor >= 0),
  low_stock_threshold INTEGER CHECK (low_stock_threshold IS NULL OR low_stock_threshold >= 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  CHECK (product_type != 'consumable' OR selling_price_minor IS NULL)
);
''',
    '''
CREATE TABLE users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  display_name TEXT NOT NULL CHECK (length(trim(display_name)) > 0),
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1))
);
''',
    '''
CREATE TABLE sales (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  invoice_number TEXT,
  occurred_at TEXT NOT NULL,
  created_by INTEGER NOT NULL REFERENCES users(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  status TEXT NOT NULL CHECK (status IN ('draft', 'posted', 'reversed')),
  total_minor INTEGER NOT NULL CHECK (total_minor >= 0),
  created_at TEXT NOT NULL,
  CHECK (
    status = 'draft' OR
    (invoice_number IS NOT NULL AND length(trim(invoice_number)) > 0)
  )
);
''',
    '''
CREATE TABLE sale_lines (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  sale_id INTEGER NOT NULL REFERENCES sales(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  unit_price_minor INTEGER NOT NULL CHECK (unit_price_minor > 0),
  line_total_minor INTEGER NOT NULL CHECK (line_total_minor >= 0)
);
''',
    '''
CREATE TABLE stock_movements (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  movement_type TEXT NOT NULL CHECK (
    movement_type IN ('opening', 'receipt', 'issue', 'sale', 'correction')
  ),
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  occurred_at TEXT NOT NULL,
  description TEXT,
  document_number TEXT,
  sale_id INTEGER REFERENCES sales(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  reversed_id INTEGER REFERENCES stock_movements(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  created_by INTEGER NOT NULL REFERENCES users(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  status TEXT NOT NULL CHECK (status IN ('draft', 'posted', 'reversed')),
  created_at TEXT NOT NULL,
  CHECK (reversed_id IS NULL OR reversed_id != id),
  CHECK (
    (movement_type IN ('opening', 'receipt') AND direction = 'in') OR
    (movement_type IN ('issue', 'sale') AND direction = 'out') OR
    (movement_type = 'correction')
  )
);
''',
    '''
CREATE TABLE stock_movement_lines (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  movement_id INTEGER NOT NULL REFERENCES stock_movements(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  quantity INTEGER NOT NULL CHECK (quantity >= 0),
  line_description TEXT
);
''',
    '''
CREATE TABLE cash_transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  transaction_type TEXT NOT NULL CHECK (
    transaction_type IN ('opening', 'sale', 'expense', 'bank_deposit', 'correction')
  ),
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  occurred_at TEXT NOT NULL,
  amount_minor INTEGER NOT NULL CHECK (amount_minor >= 0),
  description TEXT,
  sale_id INTEGER REFERENCES sales(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  reversed_id INTEGER REFERENCES cash_transactions(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  balance_before_minor INTEGER CHECK (balance_before_minor IS NULL OR balance_before_minor >= 0),
  balance_after_minor INTEGER CHECK (balance_after_minor IS NULL OR balance_after_minor >= 0),
  created_by INTEGER NOT NULL REFERENCES users(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  status TEXT NOT NULL CHECK (status IN ('draft', 'posted', 'reversed')),
  created_at TEXT NOT NULL,
  CHECK (reversed_id IS NULL OR reversed_id != id),
  CHECK (
    (transaction_type IN ('opening', 'sale') AND direction = 'in') OR
    (transaction_type IN ('expense', 'bank_deposit') AND direction = 'out') OR
    (transaction_type = 'correction')
  )
);
''',
    '''
CREATE TABLE documents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  stock_movement_id INTEGER REFERENCES stock_movements(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  cash_transaction_id INTEGER REFERENCES cash_transactions(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
  sale_id INTEGER REFERENCES sales(id) ON UPDATE RESTRICT ON DELETE RESTRICT,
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
''',
    '''
CREATE TABLE app_settings (
  key TEXT PRIMARY KEY NOT NULL CHECK (length(trim(key)) > 0),
  value TEXT NOT NULL
);
''',
  ];

  static const List<String> indexStatements = <String>[
    'CREATE UNIQUE INDEX idx_units_name_unique ON units (lower(trim(name)));',
    'CREATE INDEX idx_products_name ON products (name);',
    'CREATE INDEX idx_products_unit_id ON products (unit_id);',
    'CREATE INDEX idx_products_active_type ON products (is_active, product_type);',
    'CREATE UNIQUE INDEX idx_sales_invoice_number ON sales (invoice_number);',
    'CREATE INDEX idx_sales_occurred_status ON sales (occurred_at, status);',
    'CREATE INDEX idx_sales_created_by ON sales (created_by);',
    'CREATE INDEX idx_sale_lines_product_sale ON sale_lines (product_id, sale_id);',
    'CREATE INDEX idx_sale_lines_sale_id ON sale_lines (sale_id);',
    'CREATE UNIQUE INDEX idx_stock_movements_sale_id ON stock_movements (sale_id);',
    'CREATE UNIQUE INDEX idx_stock_movements_reversed_id ON stock_movements (reversed_id);',
    'CREATE INDEX idx_stock_movements_occurred_status ON stock_movements (occurred_at, status);',
    'CREATE INDEX idx_stock_movements_created_by ON stock_movements (created_by);',
    'CREATE INDEX idx_stock_movement_lines_product_movement ON stock_movement_lines (product_id, movement_id);',
    'CREATE INDEX idx_stock_movement_lines_movement_id ON stock_movement_lines (movement_id);',
    'CREATE UNIQUE INDEX idx_cash_transactions_sale_id ON cash_transactions (sale_id);',
    'CREATE UNIQUE INDEX idx_cash_transactions_reversed_id ON cash_transactions (reversed_id);',
    'CREATE INDEX idx_cash_transactions_occurred_status ON cash_transactions (occurred_at, status);',
    'CREATE INDEX idx_cash_transactions_created_by ON cash_transactions (created_by);',
    '''
CREATE UNIQUE INDEX idx_cash_transactions_single_opening
  ON cash_transactions (transaction_type)
  WHERE transaction_type = 'opening' AND status IN ('posted', 'reversed');
''',
    'CREATE UNIQUE INDEX idx_documents_stock_movement_id ON documents (stock_movement_id);',
    'CREATE UNIQUE INDEX idx_documents_cash_transaction_id ON documents (cash_transaction_id);',
    'CREATE UNIQUE INDEX idx_documents_sale_id ON documents (sale_id);',
  ];

  static const List<String> triggerStatements = <String>[
    // Only opening stock movements may have quantity = 0.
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
    // At most one posted/reversed opening line per product_id.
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
  WHERE l.product_id = NEW.product_id
    AND m.movement_type = 'opening'
    AND m.status IN ('posted', 'reversed')
)
BEGIN
  SELECT RAISE(ABORT, 'Product already has an opening stock balance.');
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
  WHERE l.id != NEW.id
    AND l.product_id = NEW.product_id
    AND m.movement_type = 'opening'
    AND m.status IN ('posted', 'reversed')
)
BEGIN
  SELECT RAISE(ABORT, 'Product already has an opening stock balance.');
END;
''',
    '''
CREATE TRIGGER trg_stock_movements_single_opening_on_post
BEFORE UPDATE OF movement_type, status ON stock_movements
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
  SELECT RAISE(ABORT, 'Product already has an opening stock balance.');
END;
''',
    // Only opening cash transactions may have amount_minor = 0.
    '''
CREATE TRIGGER trg_cash_transactions_positive_amount_insert
BEFORE INSERT ON cash_transactions
FOR EACH ROW
WHEN NEW.transaction_type != 'opening' AND NEW.amount_minor <= 0
BEGIN
  SELECT RAISE(ABORT, 'Only opening cash transactions may have zero amount.');
END;
''',
    '''
CREATE TRIGGER trg_cash_transactions_positive_amount_update
BEFORE UPDATE OF transaction_type, amount_minor ON cash_transactions
FOR EACH ROW
WHEN NEW.transaction_type != 'opening' AND NEW.amount_minor <= 0
BEGIN
  SELECT RAISE(ABORT, 'Only opening cash transactions may have zero amount.');
END;
''',
    // Sale lines may reference saleable products only.
    '''
CREATE TRIGGER trg_sale_lines_saleable_only_insert
BEFORE INSERT ON sale_lines
FOR EACH ROW
WHEN EXISTS (
  SELECT 1 FROM products p
  WHERE p.id = NEW.product_id AND p.product_type != 'saleable'
)
BEGIN
  SELECT RAISE(ABORT, 'Consumable products cannot be sold.');
END;
''',
    '''
CREATE TRIGGER trg_sale_lines_saleable_only_update
BEFORE UPDATE OF product_id ON sale_lines
FOR EACH ROW
WHEN EXISTS (
  SELECT 1 FROM products p
  WHERE p.id = NEW.product_id AND p.product_type != 'saleable'
)
BEGIN
  SELECT RAISE(ABORT, 'Consumable products cannot be sold.');
END;
''',
    '''
CREATE TRIGGER trg_products_prevent_consumable_if_sold
BEFORE UPDATE OF product_type ON products
FOR EACH ROW
WHEN NEW.product_type = 'consumable' AND EXISTS (
  SELECT 1 FROM sale_lines sl WHERE sl.product_id = NEW.id
)
BEGIN
  SELECT RAISE(ABORT, 'Cannot change sold product to consumable.');
END;
''',
  ];

  static const List<String> seedStatements = <String>[
    '''
INSERT OR IGNORE INTO users (id, display_name, is_active)
VALUES (1, 'المستخدم الرئيسي', 1);
''',
    '''
INSERT OR IGNORE INTO app_settings (key, value) VALUES
  ('currency', 'YER'),
  ('schema_version', '1'),
  ('active_user_id', '1'),
  ('require_receipt_document', 'false');
''',
  ];

  /// Executes all v1 DDL statements (tables, indexes, triggers) and seeds
  /// initial user & application settings within [executor].
  static Future<void> createAll(DatabaseExecutor executor) async {
    for (final sql in tableStatements) {
      await executor.execute(sql);
    }
    for (final sql in indexStatements) {
      await executor.execute(sql);
    }
    for (final sql in triggerStatements) {
      await executor.execute(sql);
    }
    for (final sql in seedStatements) {
      await executor.execute(sql);
    }
  }
}
