# ADR-005: SAF `.ssmsbackup` Archive & Staged Verify-Before-Swap Restore

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

SQLite databases and attachment files stored inside Android's app-private directory are deleted when the app is uninstalled. Relying on Android Auto Backup (`android:allowBackup="true"`) is non-deterministic across OEMs/accounts and risks restoring an out-of-sync database without its matching local `documents/` images. Restoring a corrupted or incomplete backup directly into live paths could destroy active business data.

## Decision

1. **Disable Android Auto Backup**
   - Configure `android:allowBackup="false"` in `android/app/src/main/AndroidManifest.xml` so backup and recovery are explicit, deterministic, and user-controlled.

2. **Android Storage Access Framework (SAF) `.ssmsbackup` Package**
   - Export and import backup archives through Android Storage Access Framework (SAF) so the user saves/picks `.ssmsbackup` files outside app-private storage (surviving app uninstall/reinstall).
   - A `.ssmsbackup` file is a ZIP archive containing:
     - `manifest.json`: backup format version, app version, SQLite schema version, creation timestamp (ISO 8601), database SHA-256 checksum, and a list of every `documents/` relative path with its SHA-256 digest and byte size.
     - Consistent SQLite database snapshot generated via WAL checkpoint + `VACUUM INTO` into a staging file (never copying a live WAL database file mid-write).
     - `documents/` folder containing all attachment files referenced by the database.

3. **Staged Verify-Before-Swap Restore**
   - Restore executes strictly in a staging area and **never touches active data until verification succeeds and the user confirms replacement**:
     1. Extract the selected `.ssmsbackup` archive into a clean temporary staging directory (rejecting path-traversal entries).
     2. Parse and validate `manifest.json` (required fields, supported backup version, compatible DB schema version).
     3. Verify SHA-256 checksums for the staged SQLite snapshot and every listed file under `documents/`.
     4. Open the staged SQLite DB and verify `PRAGMA integrity_check` passes and every non-null `documents.file_path` row exists in staged `documents/`.
     5. Prompt the user for explicit confirmation before overwriting active local data.
     6. Close the active DB connection, perform an atomic/rollback-safe swap of the staged SQLite DB and `documents/` directory into active storage, reopen the DB, and clean up staging artifacts.
   - If any validation, checksum, or integrity check fails, abort cleanly, delete staging artifacts, leave the active database and images completely untouched, and display a clear Arabic error message.

## Consequences

- Full survival across app uninstall/reinstall when users keep `.ssmsbackup` exports in external/user-chosen locations.
- Corrupted, tampered, or incomplete archives cannot corrupt active business records or leave dangling image paths.
- Future schema versions must remain backward-compatible or run migrations after a validated restore when opening an older schema version.
