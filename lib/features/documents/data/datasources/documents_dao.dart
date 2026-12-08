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
      orderBy: 'id ASC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return rows.single;
  }

  Future<List<Map<String, Object?>>> listBySource({
    required DocumentSourceType sourceType,
    required int sourceId,
    TransactionContext? tx,
  }) async {
    final executor = await _appDatabase.executorFor(tx);
    return executor.query(
      DbTables.documents,
      where: '${sourceType.columnName} = ?',
      whereArgs: <Object?>[sourceId],
      orderBy: 'id ASC',
    );
  }

  Future<List<Map<String, Object?>>> listBySourceIds({
    required DocumentSourceType sourceType,
    required List<int> sourceIds,
    TransactionContext? tx,
  }) async {
    if (sourceIds.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final executor = await _appDatabase.executorFor(tx);
    final rows = <Map<String, Object?>>[];
    const chunkSize = 500;
    for (var start = 0; start < sourceIds.length; start += chunkSize) {
      final end = (start + chunkSize) > sourceIds.length
          ? sourceIds.length
          : start + chunkSize;
      final chunk = sourceIds.sublist(start, end);
      final placeholders = List<String>.filled(chunk.length, '?').join(', ');
      final chunkRows = await executor.query(
        DbTables.documents,
        where: '${sourceType.columnName} IN ($placeholders)',
        whereArgs: chunk,
        orderBy: 'id ASC',
      );
      rows.addAll(chunkRows);
    }
    return rows;
  }

  Future<List<Map<String, Object?>>> findRowsByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) async {
    if (documentIds.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final executor = await _appDatabase.executorFor(tx);
    final placeholders = List<String>.filled(
      documentIds.length,
      '?',
    ).join(', ');
    return executor.query(
      DbTables.documents,
      columns: const <String>['id', 'file_path'],
      where: '${sourceType.columnName} = ? AND id IN ($placeholders)',
      whereArgs: <Object?>[sourceId, ...documentIds],
      orderBy: 'id ASC',
    );
  }

  Future<int> deleteByIdsForSource({
    required DocumentSourceType sourceType,
    required int sourceId,
    required List<int> documentIds,
    TransactionContext? tx,
  }) async {
    if (documentIds.isEmpty) {
      return 0;
    }
    final executor = await _appDatabase.executorFor(tx);
    final placeholders = List<String>.filled(
      documentIds.length,
      '?',
    ).join(', ');
    return executor.delete(
      DbTables.documents,
      where: '${sourceType.columnName} = ? AND id IN ($placeholders)',
      whereArgs: <Object?>[sourceId, ...documentIds],
    );
  }
}
