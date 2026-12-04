import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:stock_sales_management_system/main.dart';

void main() {
  testWidgets('MainApp renders initial RTL Arabic shell widget tree', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(MainApp), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('الرئيسية'), findsWidgets);
  });

  test('sqflite_common_ffi opens an in-memory SQLite database', () async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    try {
      await db.execute('PRAGMA foreign_keys = ON;');
      final result = await db.rawQuery('PRAGMA foreign_keys;');
      expect(result.single.values.single, 1);
    } finally {
      await db.close();
    }
  });
}
