import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check_architecture.dart';

void main() {
  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('arch_check_test_');
    File('${tempRoot.path}/pubspec.yaml')
        .writeAsStringSync('name: sample_app\n');
  });

  tearDown(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  void writeLibFile(String relPath, String content) {
    final file = File('${tempRoot.path}/lib/$relPath');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(content);
  }

  test('passes when Clean Architecture boundaries are respected', () {
    writeLibFile(
      'core/domain/money.dart',
      'class Money { const Money(this.minor); final int minor; }\n',
    );
    writeLibFile(
      'features/sales/domain/entities/sale.dart',
      "import '../../../../core/domain/money.dart';\nclass Sale {}\n",
    );
    writeLibFile(
      'features/sales/domain/repositories/sale_repository.dart',
      "import '../entities/sale.dart';\nabstract class SaleRepository {}\n",
    );
    writeLibFile(
      'features/sales/domain/usecases/create_sale.dart',
      "import '../repositories/sale_repository.dart';\nclass CreateSale {}\n",
    );
    writeLibFile(
      'features/sales/data/sale_repository_impl.dart',
      "import 'dart:io';\n"
          "import 'package:sqflite/sqflite.dart';\n"
          "import '../domain/repositories/sale_repository.dart';\n"
          'class SaleRepositoryImpl implements SaleRepository {}\n',
    );
    writeLibFile(
      'features/sales/presentation/sales_page.dart',
      "import 'package:flutter/material.dart';\n"
          "import '../domain/usecases/create_sale.dart';\n"
          'class SalesPage {}\n',
    );

    final result = checkArchitecture(tempRoot);
    expect(result.violations, isEmpty);
    expect(result.checkedFiles, 6);
  });

  test('flags flutter, sqflite, and dart:io imports in domain/', () {
    writeLibFile(
      'features/stock/domain/bad_usecase.dart',
      "import 'dart:io';\n"
          "import 'package:flutter/material.dart';\n"
          "import 'package:sqflite/sqflite.dart';\n"
          'class BadUseCase {}\n',
    );

    final result = checkArchitecture(tempRoot);
    expect(result.violations, hasLength(3));
  });

  test('flags transitive core/ impurity imported by domain/', () {
    writeLibFile(
      'core/utils/file_helper.dart',
      "import 'dart:io';\nclass FileHelper {}\n",
    );
    writeLibFile(
      'features/stock/domain/usecases/export_something.dart',
      "import 'package:sample_app/core/utils/file_helper.dart';\n"
          'class ExportSomething {}\n',
    );

    final result = checkArchitecture(tempRoot);
    expect(result.violations, hasLength(1));
    expect(result.violations.single.filePath, 'core/utils/file_helper.dart');
  });

  test(
    'flags presentation/ importing data/, sqflite, or domain/repositories/',
    () {
      writeLibFile(
        'features/cashbox/data/cashbox_repo_impl.dart',
        'class CashboxRepoImpl {}\n',
      );
      writeLibFile(
        'features/cashbox/domain/repositories/cashbox_repo.dart',
        'abstract class CashboxRepo {}\n',
      );
      writeLibFile(
        'features/cashbox/presentation/cashbox_page.dart',
        "import 'package:sqflite/sqflite.dart';\n"
            "import '../data/cashbox_repo_impl.dart';\n"
            "import '../domain/repositories/cashbox_repo.dart';\n"
            'class CashboxPage {}\n',
      );

      final result = checkArchitecture(tempRoot);
      expect(result.violations, hasLength(3));
    },
  );

  test('ignores import strings inside comments and code literals', () {
    writeLibFile(
      'features/products/domain/note.dart',
      "// import 'package:flutter/material.dart';\n"
          'class Note {\n'
          "  static const sample = \"import 'dart:io';\";\n"
          '}\n',
    );

    final result = checkArchitecture(tempRoot);
    expect(result.violations, isEmpty);
  });
}
