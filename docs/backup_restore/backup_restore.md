# توثيق فيتشر النسخ الاحتياطي والاستعادة (`backup_restore`)

> **النطاق:** إنشاء أرشيفات نسخ احتياطي كاملة بصيغة `.ssmsbackup` (قاعدة البيانات SQLite + مجلد `documents/` + `manifest.json` ببصمات `SHA-256`)، وتصديرها واستيرادها عبر Android SAF، وتطبيق الاستعادة المرحلية الآمنة (Staged Verify-Before-Swap وفق ADR-005).

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** فحص وإنشاء واستعادة أرشيف `.ssmsbackup` عبر `BackupArchiveService`، بوابة `SafBackupGateway` (`FilePickerSafGateway`)، وشاشة `BackupRestoreScreen`.
- **تؤثّر على التطبيق كله عند الاستعادة:** تستبدل ملف SQLite ومجلد `documents/` بأمان وتحدث `last_backup_at` عند التصدير.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `backup_restore_providers.dart`
- **Domain (`lib/features/backup_restore/domain/`):**
  - `entities/`: `backup_manifest.dart` (`BackupFileDigest`, `BackupManifest`), `backup_preview_summary.dart`, `backup_result.dart` (`BackupResult`, `PickedBackupFile`, `StagedBackupInspection`)
  - `repositories/`: `backup_repository.dart`, `saf_backup_gateway.dart`
  - `usecases/`: `create_backup_usecase.dart`, `inspect_backup_usecase.dart`, `restore_backup_usecase.dart`
- **Data (`lib/features/backup_restore/data/`):**
  - `datasources/`: `file_picker_saf_gateway.dart`
  - `repositories/`: `backup_repository_impl.dart`
  - `services/`: `backup_archive_service.dart`
- **Presentation (`lib/features/backup_restore/presentation/`):**
  - `controllers/`: `backup_restore_controller.dart`
  - `screens/`: `backup_restore_screen.dart`

---

## 3. المسارات والتنقل (Routes & Navigation)
- **`AppRoutes.backupRestore` (`/backup-restore`):** شاشة `BackupRestoreScreen` مسجّلة على `rootNavigatorKey` وتُفتح من `AppDrawer` أو `MorePlaceholderScreen` أو `SettingsScreen`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`BackupManifest` (`manifest.json`):**
  - الثوابت: `currentFormatVersion = '1.0'`, `manifestFileName = 'manifest.json'`, `databaseEntryPath = 'database.sqlite'`.
  - الحقول: `{backupFormatVersion, schemaVersion, appVersion, createdAt, database (BackupFileDigest), documents (List<BackupFileDigest>)}`.
- **`BackupFileDigest`:** `{String path, String sha256, int sizeBytes}`.
- **`BackupPreviewSummary`:** `{String? fileName, DateTime createdAt, int schemaVersion, String appVersion, Map<String, int> tableRowCounts, int documentCount}`.
- **`BackupResult`:** `{fileName, createdAt, documentCount, archiveSizeBytes, savedUri}`.
- **`StagedBackupInspection`:** `{BackupPreviewSummary summary, Uint8List archiveBytes}`.

### 4.2 حالات الاستخدام والعقود
- `CreateBackupUseCase`: تنشئ الأرشيف وتفتح حوار الحفظ عبر `SafBackupGateway.saveBackupBytes`.
- `InspectBackupUseCase`: `pickAndInspect()` (اختيار ملف وفحصه مرحلياً)، و`inspectBytes(...)`.
- `RestoreBackupUseCase`: تنفّذ الفحص الكامل قبل أي استبدال ثم تستعيد القاعدة والملفات.
- **`SafBackupGateway`:** `saveBackupBytes({required fileName, required bytes})` و`pickBackupFileBytes()`.

---

## 5. آلية الأرشفة والاستعادة الآمنة (`BackupArchiveService`)
1. **عند الإنشاء (`buildBackupArchive`):**
   - تنفيذ `PRAGMA wal_checkpoint(TRUNCATE);` لضمان دمج سجل WAL.
   - أخذ لقطة متماسكة عبر `VACUUM INTO '<stagedDbPath>'`.
   - حساب `SHA-256` لملف القاعدة ولكل ملف داخل `documents/` وبناء `manifest.json` داخل ملف ZIP `.ssmsbackup`.
   - تحديث `last_backup_at` في `app_settings`.
2. **عند الفحص والاستعادة (ADR-005 Verify-Before-Swap):**
   - فك الضغط داخل مجلد مؤقت مع رفض أي مسارات غير آمنة (`..` أو خارج `documents/`).
   - التحقق من `schemaVersion` في النطاق `1..2` (`IncompatibleBackupVersionFailure`) وبصمات `SHA-256` وأحجام الملفات (`CorruptedBackupFailure`) وفحص سلامة SQLite (مع التحقق من جداول `DbTables.v1Tables` للنسخ `v1` و`DbTables.all` للنسخ `v2`).
   - قبل الاستبدال: تُغلق `AppDatabase`، يُعمل تبديل آمن مع القدرة على التراجع (Rollback) إن فشل النقل، ثم يعاد فتح القاعدة (فتترقى نسخ `v1` تلقائياً إلى `v2` مع ربطها بـ `المخزن الرئيسي` دون فقدان بيانات).

---

## 6. مزودات Riverpod وإبطال الكاش (`Providers`)
- **في `lib/core/di/backup_restore_providers.dart`:** `safBackupGatewayProvider` (قابل للاستبدال في الاختبارات)، `backupArchiveServiceProvider`, `backupRepositoryProvider`, وProviders لكل UseCase من الـ 3.
- **في `presentation/controllers/backup_restore_controller.dart`:**
  - `backupRestoreControllerProvider` (`AsyncNotifierProvider<BackupRestoreController, BackupRestoreViewState>`): يدير `createBackup()`, `pickAndInspectBackup()`, `confirmRestore(inspection)`، ويعمل `ref.invalidate(settingsControllerProvider)`.
  - عند الحاجة لإبطال كافة القراءات بعد الاستعادة تتوفر دالة `bumpAllDataVersions(Ref ref)` في `lib/core/di/core_providers.dart`.

---

## 7. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/backup_restore/backup_manifest_and_usecases_test.dart`
- **Integration (SQLite + ZIP):** `test/integration/features/backup_restore/backup_restore_sqlite_test.dart`
- **Widget:** `test/widget/features/backup_restore/backup_restore_screen_test.dart`
