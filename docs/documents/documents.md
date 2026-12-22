# توثيق فيتشر المستندات والماسح المحلي (`documents`)

> **النطاق:** التقاط/اختيار صور المستندات والعمل عليها أوفلاين بالكامل (قص منظوري بأسلوب واتساب من الزوايا والأضلاع + تدوير + سطوع وتباين)، ثم تهيئتها مؤقتاً كمسودة `PendingDocumentDraft` وتثبيتها ذرياً داخل معاملة العملية الأم في مجلد `documents/YYYY/MM/<uuid>.jpg`.

---

## 1. حدود المسؤولية (Ownership)
- **تملك:** جدول `documents`، واجهة `DocumentScannerEditorScreen`، شبكة القص `DocumentCornerCropper`، ويدجت الإرفاق المفرد `DocumentAttachmentField` والمتعدد `MultiDocumentAttachmentField`، ونافذة المعاينة `DocumentPreviewDialog` (مع دعم المعرض Swipe)، ومعالج الصور المحلي `OfflineDocumentImageProcessor`، ومخزن الملفات `LocalDocumentStorage`.
- **تنظيم الحذف الدائم:** تحظر حذف الملفات الدائمة عبر `deleteTempDocument`، وتوفر `deleteCommittedDocument` / `DeleteSourceDocumentsUseCase` لحذف مرفقات عملية مُعدّلة فقط بعد نجاح معاملة SQLite.

---

## 2. خريطة الملفات الكاملة (Exact File Map)
- **DI (`lib/core/di/`):** `documents_providers.dart`
- **Domain (`lib/features/documents/domain/`):**
  - `entities/`: `document_attachment.dart`, `document_corner_points.dart` (`DocumentPoint`, `DocumentCornerPoints`), `document_edit_params.dart`, `document_source_type.dart`, `document_type.dart`, `pending_document_draft.dart`
  - `repositories/`: `documents_repository.dart`
  - `services/`: `document_image_processor.dart`, `document_storage_contract.dart`
  - `usecases/`: `process_document_image_usecase.dart`, `stage_temporary_document_usecase.dart`, `discard_temp_document_usecase.dart`, `commit_pending_document_usecase.dart`, `commit_pending_documents_usecase.dart`, `get_source_document_usecase.dart`, `get_source_documents_usecase.dart`, `delete_source_documents_usecase.dart`, `read_document_bytes_usecase.dart`, `resolve_document_path_usecase.dart`
- **Data (`lib/features/documents/data/`):**
  - `datasources/`: `documents_dao.dart`
  - `repositories/`: `documents_repository_impl.dart`
  - `services/`: `offline_document_image_processor.dart`
  - `storage/`: `document_temp_directory_provider.dart`, `local_document_storage.dart`
- **Presentation (`lib/features/documents/presentation/`):**
  - `screens/`: `document_scanner_editor_screen.dart`, `in_app_camera_capture_screen.dart`
  - `services/`: `document_media_picker.dart`
  - `widgets/`: `document_attachment_field.dart`, `multi_document_attachment_field.dart`, `document_crop_overlay.dart` (`DocumentCornerCropper`), `document_preview_dialog.dart` (`DocumentPreviewDialog.show` & `DocumentPreviewDialog.showGallery`)

---

## 3. التنقل والتكامل مع الشاشات الأخرى (Integration)
- لا تملك تبويباً مستقلاً أو مسار `GoRoute` خاصاً بها؛ تُفتح عبر `Navigator.push` / `showDialog` انطلاقاً من:
  - `DocumentAttachmentField` داخل شاشات: `StockReceiptScreen`, `StockIssueScreen`, `CashExpenseScreen`, `BankDepositScreen`, `CreateSaleScreen`.
  - `DocumentPreviewDialog` لعرض مستند محفوظ في `StockLedgerScreen` و`CashboxScreen` و`SaleDetailsScreen`.

---

## 4. الكيانات وحالات الاستخدام والعقود (Domain)

### 4.1 الكيانات والأنواع
- **`DocumentSourceType`:** `stockMovement` (`'stock_movement_id'`), `cashTransaction` (`'cash_transaction_id'`), `sale` (`'sale_id'`).
- **`DocumentType`:**
  - `receiptSlip` (`'receipt_slip'` — `'سند توريد'`)
  - `issuePermit` (`'issue_permit'` — `'أمر تصريف'`)
  - `bankDepositSlip` (`'bank_deposit_slip'` — `'إيصال إيداع بنكي'`)
  - `expenseReceipt` (`'expense_receipt'` — `'سند مصروف'`)
  - `saleDocument` (`'sale_document'` — `'مستند فاتورة'`)
- **`DocumentCornerPoints`:** 4 نقاط مطبّعة `[0.0 .. 1.0]` (`topLeft`, `topRight`, `bottomRight`, `bottomLeft`)؛ تفحص التحدب والحدود الدنيا (`minEdgeLength = 0.02`, `minNormalizedArea = 0.001`).
- **`DocumentEditParams`:** `{corners, quarterTurns (0..3), fineAngleDegrees (-45..45), brightness (-0.5..0.5), contrast (0.5..2.0)}`.
- **`PendingDocumentDraft`:** `{String tempFilePath, DocumentType documentType, String? originalFileName}`.
- **`DocumentAttachment`:** `{id, sourceType, sourceId, documentType, relativePath ('documents/YYYY/MM/<uuid>.jpg'), originalFileName?, createdAt}`.

### 4.2 حالات الاستخدام والعقود
- `ProcessDocumentImageUseCase`: ينفذ التحويل المنظوري/التدوير/التعديل الضوئي عبر `DocumentImageProcessor` (`OfflineDocumentImageProcessor`).
- `StageTemporaryDocumentUseCase`: يحفظ البايتات في مجلد مؤقت ويُرجع المسار المؤقت.
- `DiscardTempDocumentUseCase`: يحذف الملف المؤقت فقط (ويرفض أي مسار داخل `documents/` الدائمة).
- `CommitPendingDocumentUseCase` و`CommitPendingDocumentsUseCase`: يثبّتان مسودة أو دفعة مسودات `PendingDocumentDraft` لعملية (`sourceType`, `sourceId`) داخل `TransactionContext tx` مع تنظيف أي ملف مكتوب على القرص إذا فشلت الدفعة.
- `GetSourceDocumentUseCase`, `GetSourceDocumentsUseCase`, `ReadDocumentBytesUseCase`, `ResolveDocumentPathUseCase`: لقراءة وعرض المستندات المرفقة (أو جلبها دفعياً عبر `DocumentsRepository.listBySourceIds`).
- `DeleteSourceDocumentsUseCase`: يحذف صفوف المستندات المحددة عند تعديل عملية، ويُرجع المسارات النسبية لتنظيف الملفات بعد التزام المعاملة عبر `cleanupCommittedFiles`.

---

## 5. قاعدة البيانات والتخزين المحلي (`SQLite` + Files)
- **جدول `documents`:**
  - `(id, stock_movement_id, cash_transaction_id, sale_id, document_type, file_path, original_file_name, created_at)`
  - قيد `CHECK`: مفتاح أب واحد فقط غير `NULL` (`XOR`).
  - فهارس غير فريدة منذ `v2`: `idx_documents_stock_movement_id`, `idx_documents_cash_transaction_id`, `idx_documents_sale_id` ← تدعم **عدداً غير محدود من الصور لكل عملية** دون مضاعفة الصفوف في `CashboxDao` و`ReportsDao`.
- **التخزين الدائم:** يُخزّن في SQLite المسار النسبي `documents/YYYY/MM/<uuid>.jpg` فقط حتى تبقى قاعدة البيانات والنسخ الاحتياطية محمولة بين الأجهزة.

---

## 6. مزودات Riverpod (`documents_providers.dart`)
- `documentTempDirectoryProvider` (قابل للاستبدال في الاختبارات بـ `FixedTempDirectoryProvider`)
- `documentImageProcessorProvider` (`OfflineDocumentImageProcessor`)
- `documentMediaPickerProvider` (`ImagePickerDocumentMediaPicker` — قابل للاستبدال في اختبارات الـ Widget؛ يفتح شاشة الكاميرا المدمجة `InAppCameraCaptureScreen` المعتمدة على `package:camera` / Android CameraX للتصوير داخل التطبيق دون مغادرة `MainActivity`، ويستخدم `image_picker` للمعرض فقط بحد أقصى `2048px`)
- `documentStorageProvider`, `documentsDaoProvider`, `documentsRepositoryProvider`
- وProviders لجميع UseCases السبع.

---

## 7. القواعد والمزالق التقنية (Invariants & AI Pitfalls)
- **القص بأسلوب واتساب (زوايا + أضلاع):** `DocumentCornerCropper` في `document_crop_overlay.dart` يدعم سحب **كل من الزوايا الأربع وأضلاع الإطار الأربعة** (`_activeCornerIndex` و`_activeEdgeIndex`) لتحريك حافة كاملة أفقياً/عمودياً/مائلاً مع الحفاظ على التحدب.
- **مستند مؤقت أولاً:** لا تكتب في `documents/` الدائم قبل نجاح معاملة حفظ العملية الأم؛ لو ألغى المستخدم النموذج استدعِ `DiscardTempDocumentUseCase`.
- **أوفلاين 100%:** المعالجة تستخدم مكتبة `image` وPure Dart محلياً دون ML Kit سحابي أو إنترنت.
- **كاميرا مدمجة داخل التطبيق (CameraX):** بدلاً من إطلاق تطبيق الكاميرا الخارجي عبر Android Intent (الذي كان يدفع النظام لإغلاق `MainActivity` ومسح بيانات النماذج)، تستخدم جميع شاشات العمليات الست (`StockReceiptScreen`, `StockIssueScreen`, `StockTransferScreen`, `CreateSaleScreen`, `CashExpenseScreen`, `BankDepositScreen`) وميزة إعادة التصوير شاشة `InAppCameraCaptureScreen` المبنية على حزمة Flutter الرسمية `camera` (دقة `ResolutionPreset.veryHigh` دون صوت، مع تحكم الفلاش والتركيز باللمس وإدارة دورة الحياة `WidgetsBindingObserver`)، مع قفل تزامن `_isBusy` في `MultiDocumentAttachmentField` لمنع تكرار النقر أو التعليق.

---

## 8. الاختبارات المرتبطة (Tests)
- **Unit:** `test/unit/features/documents/`: `documents_usecases_test.dart`, `document_corner_points_test.dart`, `local_document_storage_test.dart`, `offline_document_image_processor_test.dart`
- **Integration (SQLite):** `test/integration/features/documents/documents_repository_integration_test.dart`
- **Widget:** `test/widget/features/documents/document_scanner_and_field_widget_test.dart`
