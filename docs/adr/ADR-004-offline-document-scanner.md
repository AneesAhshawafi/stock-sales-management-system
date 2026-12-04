# ADR-004: Single-Attachment Policy & 100% Offline Document Scanner

- **Status:** Accepted
- **Date:** 2026-12-04

## Context

Operations (stock receipts, stock issues, bank deposits, expenses, or sales) can attach supporting document photos (receipts, permits, deposit slips) that appear in ledger details and exported PDF reports. The target Android environment must operate reliably 100% offline, including on devices without Google Play Services or cloud connectivity.

## Decision

1. **Maximum 1 Attachment per Operation**
   - Each operation may link to **at most 1 document record** in `documents`.
   - `documents` stores nullable FKs (`stock_movement_id`, `cash_transaction_id`, `sale_id`), enforces via `CHECK` that **exactly one** source FK is non-null, and enforces `UNIQUE` constraints on each source FK column so no operation can hold multiple attachments.
   - Images are stored as files inside the app's private `documents/` directory with unique internal filenames; SQLite stores only the relative file path (`file_path`), never raw image bytes.

2. **100% Offline Flutter + `image` Package Scanner & Editor**
   - Capture/selection uses local camera or gallery (`image_picker`) with **zero Play Services, ML Kit, or cloud OCR/scanner dependencies**.
   - Processing and editing are implemented offline in Flutter using the pure-Dart `image` package:
     - Interactive **4-corner manual perspective cropper** (draggable corner handles over the captured photo, followed by perspective warp/rectification).
     - **Rotation:** quick `90°`, `180°`, `270°` rotation plus custom fine-angle rotation.
     - **Enhancement:** adjustable brightness and contrast controls.
     - **Reset to Original:** ability to discard edits and restore the original captured image (or retake/re-pick).
     - **Preview Before Approval:** the edited image is previewed and written to persistent app storage + `documents` only after explicit user approval; cancelling leaves no orphaned approved attachment.

## Consequences

- Zero runtime dependency on Google Play Services or external network access.
- Predictable storage footprint and deterministic 1:1 document rendering inside PDF exports alongside each transaction.
- Perspective warp and filter rendering on high-resolution camera captures should run in background isolates (e.g., `compute` / `Isolate.run`) in presentation/infrastructure to keep the UI responsive.
