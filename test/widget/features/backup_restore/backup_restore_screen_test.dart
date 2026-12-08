import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/di/backup_restore_providers.dart';
import 'package:stock_sales_management_system/core/di/settings_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/local_user.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_preview_summary.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/entities/backup_result.dart';
import 'package:stock_sales_management_system/features/backup_restore/domain/repositories/backup_repository.dart';
import 'package:stock_sales_management_system/features/backup_restore/presentation/screens/backup_restore_screen.dart';
import 'package:stock_sales_management_system/features/settings/domain/entities/app_settings_state.dart';
import 'package:stock_sales_management_system/features/settings/domain/repositories/settings_repository.dart';

class _FakeSettingsRepository implements SettingsRepository {
  DateTime? lastBackupAt;

  @override
  Future<LocalUser> createUser(String displayName) =>
      throw UnimplementedError();

  @override
  Future<LocalUser> renameUser({
    required int userId,
    required String displayName,
  }) => throw UnimplementedError();

  @override
  Future<void> deleteUser(int userId) => throw UnimplementedError();

  @override
  Future<AppSettingsState> getAppSettings() async => AppSettingsState(
    activeUserId: 1,
    requireReceiptDocument: false,
    currency: 'YER',
    schemaVersion: 1,
    lastBackupAt: lastBackupAt,
  );

  @override
  Future<LocalUser?> getUserById(int userId) => throw UnimplementedError();

  @override
  Future<List<LocalUser>> getUsers() => throw UnimplementedError();

  @override
  Future<bool> hasLedgerReferences(int userId) => throw UnimplementedError();

  @override
  Future<void> setActiveUserId(int userId) => throw UnimplementedError();

  @override
  Future<void> setRequireReceiptDocument(bool required) =>
      throw UnimplementedError();

  @override
  Future<void> setOnboardingCompleted(bool completed) =>
      throw UnimplementedError();

  @override
  Future<bool> isActiveWarehouseExists(int warehouseId) =>
      throw UnimplementedError();

  @override
  Future<void> setSalesWarehouseId(int warehouseId) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableCentralWorkingDate(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableOperationDateReminder(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<void> setEnableLowStockAlerts(bool enabled) =>
      throw UnimplementedError();

  @override
  Future<LocalUser> setUserActive({
    required int userId,
    required bool isActive,
  }) => throw UnimplementedError();
}

class _FakeBackupRepository implements BackupRepository {
  _FakeBackupRepository(this._settingsRepo);

  final _FakeSettingsRepository _settingsRepo;
  bool shouldFailInspect = false;

  @override
  Future<BackupResult?> createBackup() async {
    final now = DateTime(2026, 12, 4, 16, 45);
    _settingsRepo.lastBackupAt = now;
    return BackupResult(
      fileName: 'stock_backup_20261204_164500.ssmsbackup',
      createdAt: now,
      documentCount: 2,
      archiveSizeBytes: 2048,
      savedUri: 'content://fake/stock_backup_20261204_164500.ssmsbackup',
    );
  }

  @override
  Future<BackupPreviewSummary> inspectBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) async {
    if (shouldFailInspect) {
      throw const CorruptedBackupFailure();
    }
    return BackupPreviewSummary(
      fileName: fileName,
      createdAt: DateTime(2026, 12, 4, 16, 45),
      schemaVersion: 1,
      appVersion: '0.1.0+1',
      tableRowCounts: const <String, int>{
        'products': 4,
        'sales': 2,
        'stock_movements': 5,
        'cash_transactions': 3,
      },
      documentCount: 2,
    );
  }

  @override
  Future<StagedBackupInspection?> pickAndInspectBackup() async {
    final bytes = Uint8List.fromList(<int>[1, 2, 3]);
    final summary = await inspectBackupBytes(
      bytes,
      fileName: 'stock_backup_20261204_164500.ssmsbackup',
    );
    return StagedBackupInspection(summary: summary, archiveBytes: bytes);
  }

  @override
  Future<BackupPreviewSummary> restoreBackupBytes(
    Uint8List archiveBytes, {
    String? fileName,
  }) {
    return inspectBackupBytes(archiveBytes, fileName: fileName);
  }
}

Widget _buildTestApp({
  required SettingsRepository settingsRepo,
  required BackupRepository backupRepo,
}) {
  return ProviderScope(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(AsyncData(settingsRepo)),
      backupRepositoryProvider.overrideWithValue(AsyncData(backupRepo)),
    ],
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: const BackupRestoreScreen(),
    ),
  );
}

void main() {
  testWidgets(
    'creates backup, shows confirmation preview on restore, and displays corrupted backup error',
    (tester) async {
      final settingsRepo = _FakeSettingsRepository();
      final backupRepo = _FakeBackupRepository(settingsRepo);

      await tester.pumpWidget(
        _buildTestApp(settingsRepo: settingsRepo, backupRepo: backupRepo),
      );
      await tester.pumpAndSettle();

      // Android uninstall notice is visible.
      expect(
        find.textContaining('حذف التطبيق من نظام أندرويد'),
        findsOneWidget,
      );

      // Create backup.
      await tester.tap(find.text('إنشاء نسخة احتياطية'));
      await tester.pumpAndSettle();
      expect(find.textContaining('تم إنشاء النسخة الاحتياطية'), findsOneWidget);

      // Restore valid backup: shows ConfirmActionDialog with preview summary.
      await tester.tap(find.text('استعادة نسخة احتياطية'));
      await tester.pumpAndSettle();

      expect(find.text('تأكيد استعادة النسخة الاحتياطية'), findsOneWidget);
      expect(find.textContaining('إصدار المخطط: v1'), findsOneWidget);

      await tester.tap(find.text('استعادة واستبدال البيانات'));
      await tester.pumpAndSettle();
      expect(find.text('تمت استعادة النسخة الاحتياطية بنجاح.'), findsOneWidget);

      // Restore corrupted backup: shows error card without dialog.
      backupRepo.shouldFailInspect = true;
      await tester.tap(find.text('استعادة نسخة احتياطية'));
      await tester.pumpAndSettle();

      expect(find.text(AppErrorMessages.corruptedBackup), findsOneWidget);
    },
  );
}
