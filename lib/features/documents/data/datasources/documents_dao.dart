import 'package:stock_sales_management_system/core/database/app_database.dart';
import 'package:stock_sales_management_system/core/database/database_schema_v1.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';

import '../../domain/entities/document_source_type.dart';

/// SQLite Data Access Object for the `documents` table.
class DocumentsDao {
  const DocumentsDao(this._appDatabase);

  final AppDatabase _appDatabase;

  Future<int> insertDocument({
    required DocumentSourceType sourceType,
    required int sourceId,
    required String documentType,
    required String filePath,
    required String createdAt,
    String? originalFileName,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final row = <String, Object?>{
      sourceType.columnName: sourceId,
      'document_type': documentType,
      'file_path': filePath,
      'original_file_name': originalFileName,
      'created_at': createdAt,
    };
    return executor.insert(DbTables.documents, row);
  }

  Future<Map<String, Object?>?> findBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    final rows = await executor.query(
      DbTables.documents,
      where: '${sourceType.columnName} = ?',
      whereArgs: <Object?>[sourceId],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }
}
