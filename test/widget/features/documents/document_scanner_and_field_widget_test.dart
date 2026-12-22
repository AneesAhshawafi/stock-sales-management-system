import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/features/documents/data/services/offline_document_image_processor.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_edit_params.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_image_processor.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_storage_contract.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/process_document_image_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/read_document_bytes_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/stage_temporary_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/presentation/screens/document_scanner_editor_screen.dart';
import 'package:stock_sales_management_system/features/documents/presentation/services/document_media_picker.dart';
import 'package:stock_sales_management_system/features/documents/presentation/services/pending_camera_recovery_store.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_attachment_field.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_crop_overlay.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_preview_dialog.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/multi_document_attachment_field.dart';

Uint8List _syntheticPng({
  int width = 80,
  int height = 60,
  int r = 30,
  int g = 110,
  int b = 220,
}) {
  final image = img.Image(width: width, height: height, numChannels: 3);
  for (final pxl in image) {
    pxl
      ..r = r
      ..g = g
      ..b = b;
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _InMemoryDocumentStorage implements DocumentStorageContract {
  final Map<String, Uint8List> tempFiles = <String, Uint8List>{};
  final Map<String, Uint8List> committedFiles = <String, Uint8List>{};
  int _counter = 0;

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      'documents/2026/12/doc_${++_counter}.jpg';

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    final rel = targetRelativePath ?? allocateRelativeDocumentPath();
    committedFiles[rel] = tempFiles[tempFilePath] ?? Uint8List(0);
    return rel;
  }

  @override
  Future<void> deleteTempDocument(String tempFilePath) async {
    tempFiles.remove(tempFilePath);
  }

  @override
  Future<void> deleteCommittedDocument(String relativePath) async {
    committedFiles.remove(relativePath);
  }

  @override
  Future<bool> documentExists(String pathOrRelativePath) async =>
      tempFiles.containsKey(pathOrRelativePath) ||
      committedFiles.containsKey(pathOrRelativePath);

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) async =>
      tempFiles[pathOrRelativePath] ?? committedFiles[pathOrRelativePath];

  @override
  String resolveAbsolutePath(String relativePath) => '/memory/$relativePath';

  @override
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    final path = '/tmp/staged_${++_counter}.$extension';
    tempFiles[path] = bytes;
    return path;
  }
}

class _FakeMediaPicker implements DocumentMediaPicker {
  _FakeMediaPicker(this.responses);

  final Map<DocumentMediaSource, PickedDocumentMedia?> responses;
  final List<DocumentMediaSource> calls = <DocumentMediaSource>[];

  @override
  Future<PickedDocumentMedia?> pickDocument(DocumentMediaSource source) async {
    calls.add(source);
    return responses[source];
  }

  @override
  Future<PickedDocumentMedia?> retrieveLostDocument() async => null;
}

class _RecordingProcessor implements DocumentImageProcessor {
  _RecordingProcessor(this._delegate);

  final DocumentImageProcessor _delegate;
  DocumentEditParams? lastParams;
  Uint8List? lastSourceBytes;

  @override
  Future<Uint8List> processImage({
    required Uint8List sourceBytes,
    required DocumentEditParams params,
  }) {
    lastSourceBytes = sourceBytes;
    lastParams = params;
    return _delegate.processImage(sourceBytes: sourceBytes, params: params);
  }
}

Widget _wrapRtlApp(Widget child, {bool disableAnimations = true}) {
  return MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light,
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  late _InMemoryDocumentStorage storage;

  setUp(() {
    storage = _InMemoryDocumentStorage();
  });

  group('DocumentScannerEditorScreen', () {
    testWidgets(
      'supports 4-corner drag, rotate 90/180/270, fine angle, brightness/contrast, reset original, retake/re-pick, live preview, and approve',
      (tester) async {
        final initialBytes = _syntheticPng(
          width: 100,
          height: 80,
          r: 220,
          g: 40,
          b: 40,
        );
        final cameraBytes = _syntheticPng(
          width: 80,
          height: 80,
          r: 40,
          g: 180,
          b: 60,
        );
        final galleryBytes = _syntheticPng(
          width: 90,
          height: 60,
          r: 50,
          g: 80,
          b: 230,
        );

        final picker = _FakeMediaPicker(
          <DocumentMediaSource, PickedDocumentMedia?>{
            DocumentMediaSource.camera: PickedDocumentMedia(
              bytes: cameraBytes,
              originalFileName: 'retaken.png',
              source: DocumentMediaSource.camera,
            ),
            DocumentMediaSource.gallery: PickedDocumentMedia(
              bytes: galleryBytes,
              originalFileName: 'repicked.png',
              source: DocumentMediaSource.gallery,
            ),
          },
        );

        final recordingProcessor = _RecordingProcessor(
          const OfflineDocumentImageProcessor(useIsolate: false),
        );
        final processUseCase = ProcessDocumentImageUseCase(recordingProcessor);
        final stageUseCase = StageTemporaryDocumentUseCase(storage);

        DocumentScannerResult? returnedResult;

        await tester.pumpWidget(
          _wrapRtlApp(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      returnedResult = await DocumentScannerEditorScreen.open(
                        context,
                        initialBytes: initialBytes,
                        documentType: DocumentType.receiptSlip,
                        originalFileName: 'initial.png',
                        mediaPicker: picker,
                        processUseCase: processUseCase,
                        stageUseCase: stageUseCase,
                      );
                    },
                    child: const Text('فتح الماسح'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('فتح الماسح'));
        await tester.pumpAndSettle();

        // Neutral #1E293B background and 4-corner cropper overlay present.
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
        expect(scaffold.backgroundColor, AppColors.textPrimary);
        expect(find.byType(DocumentCornerCropper), findsOneWidget);
        expect(find.byKey(const Key('crop_handle_top_left')), findsOneWidget);
        expect(find.byKey(const Key('crop_handle_top_right')), findsOneWidget);
        expect(
          find.byKey(const Key('crop_handle_bottom_right')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('crop_handle_bottom_left')),
          findsOneWidget,
        );

        // Drag top-left corner inward.
        await tester.drag(
          find.byKey(const Key('crop_handle_top_left')),
          const Offset(36, 36),
        );
        await tester.pump();

        // Tap 90°, 180°, 270° rotation controls.
        await tester.tap(find.text('90°'));
        await tester.pump();
        await tester.tap(find.text('180°'));
        await tester.pump();
        await tester.tap(find.text('270°'));
        await tester.pump();

        // Adjust fine angle, brightness, and contrast sliders.
        await tester.ensureVisible(find.byKey(const Key('fine_angle_slider')));
        await tester.drag(
          find.byKey(const Key('fine_angle_slider')),
          const Offset(40, 0),
        );
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('brightness_slider')));
        await tester.drag(
          find.byKey(const Key('brightness_slider')),
          const Offset(40, 0),
        );
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('contrast_slider')));
        await tester.drag(
          find.byKey(const Key('contrast_slider')),
          const Offset(40, 0),
        );
        await tester.pump();

        // Reset to original -> clears edits back to identity!
        await tester.tap(find.text('إعادة الأصل'));
        await tester.pump();
        expect(find.text('0°'), findsWidgets);

        // Retake from camera and re-pick from gallery.
        await tester.tap(find.text('إعادة التصوير'));
        await tester.pumpAndSettle();
        expect(picker.calls, <DocumentMediaSource>[DocumentMediaSource.camera]);

        await tester.tap(find.text('اختيار صورة أخرى'));
        await tester.pumpAndSettle();
        expect(picker.calls, <DocumentMediaSource>[
          DocumentMediaSource.camera,
          DocumentMediaSource.gallery,
        ]);

        // Apply 90° rotation and drag top-left handle before live preview.
        await tester.tap(find.text('90°'));
        await tester.pump();
        await tester.drag(
          find.byKey(const Key('crop_handle_top_left')),
          const Offset(24, 24),
        );
        await tester.pump();

        // Enter live processed preview step before approval.
        await tester.tap(find.text('معاينة'));
        await tester.pumpAndSettle();
        expect(find.text('معاينة النتيجة قبل الاعتماد'), findsOneWidget);
        expect(recordingProcessor.lastSourceBytes, galleryBytes);
        expect(recordingProcessor.lastParams!.normalizedQuarterTurns, 1);
        expect(recordingProcessor.lastParams!.corners.isFullFrame, isFalse);

        // Return from preview back to editor, then approve.
        await tester.tap(find.text('تعديل'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentCornerCropper), findsOneWidget);

        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();

        expect(returnedResult, isNotNull);
        expect(returnedResult!.draft.originalFileName, 'repicked.png');
        expect(returnedResult!.draft.documentType, DocumentType.receiptSlip);
        expect(
          storage.tempFiles.containsKey(returnedResult!.draft.tempFilePath),
          isTrue,
        );
        // Permanent documents/ storage must remain untouched until commit!
        expect(storage.committedFiles, isEmpty);
      },
    );

    testWidgets(
      'cancel button returns null without creating temp or permanent files',
      (tester) async {
        final initialBytes = _syntheticPng();
        var popped = false;
        DocumentScannerResult? result;

        await tester.pumpWidget(
          _wrapRtlApp(
            Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () async {
                      result = await DocumentScannerEditorScreen.open(
                        context,
                        initialBytes: initialBytes,
                        documentType: DocumentType.issuePermit,
                        processUseCase: ProcessDocumentImageUseCase(
                          const OfflineDocumentImageProcessor(
                            useIsolate: false,
                          ),
                        ),
                        stageUseCase: StageTemporaryDocumentUseCase(storage),
                      );
                      popped = true;
                    },
                    child: const Text('فتح'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('فتح'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        expect(popped, isTrue);
        expect(result, isNull);
        expect(storage.tempFiles, isEmpty);
        expect(storage.committedFiles, isEmpty);
      },
    );
  });

  group('DocumentAttachmentField', () {
    testWidgets(
      'supports attach -> thumbnail -> preview modal -> edit -> replace -> remove before posting via Riverpod providers',
      (tester) async {
        final camBytes = _syntheticPng(r: 200, g: 50, b: 50);
        final galleryBytes = _syntheticPng(r: 40, g: 160, b: 200);
        final picker = _FakeMediaPicker(
          <DocumentMediaSource, PickedDocumentMedia?>{
            DocumentMediaSource.camera: PickedDocumentMedia(
              bytes: camBytes,
              originalFileName: 'cam_receipt.png',
              source: DocumentMediaSource.camera,
            ),
            DocumentMediaSource.gallery: PickedDocumentMedia(
              bytes: galleryBytes,
              originalFileName: 'gal_receipt.png',
              source: DocumentMediaSource.gallery,
            ),
          },
        );

        PendingDocumentDraft? currentDraft;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              documentStorageProvider.overrideWith((ref) async => storage),
              documentImageProcessorProvider.overrideWithValue(
                const OfflineDocumentImageProcessor(useIsolate: false),
              ),
              documentMediaPickerProvider.overrideWithValue(picker),
            ],
            child: _wrapRtlApp(
              StatefulBuilder(
                builder: (context, setState) {
                  return Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: DocumentAttachmentField(
                        documentType: DocumentType.receiptSlip,
                        draft: currentDraft,
                        onChanged: (next) =>
                            setState(() => currentDraft = next),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        // Empty state shows camera and gallery attach buttons.
        expect(find.text('تصوير مستند'), findsOneWidget);
        expect(find.text('من المعرض'), findsOneWidget);

        // Tap camera -> opens scanner -> approve -> thumbnail appears.
        await tester.tap(find.text('تصوير مستند'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentScannerEditorScreen), findsOneWidget);

        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();

        expect(currentDraft, isNotNull);
        final firstTempPath = currentDraft!.tempFilePath;
        expect(storage.tempFiles.containsKey(firstTempPath), isTrue);
        expect(
          find.byKey(const Key('document_attachment_thumbnail')),
          findsOneWidget,
        );
        expect(find.text('سند توريد'), findsOneWidget);
        expect(find.text('cam_receipt.png'), findsOneWidget);

        // Open preview modal from thumbnail and close it.
        await tester.tap(
          find.byKey(const Key('document_attachment_thumbnail')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsOneWidget);
        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsNothing);

        // Edit existing draft -> rotate 90° and re-approve -> old temp discarded.
        await tester.tap(find.text('تعديل'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('90°'));
        await tester.pump();
        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();

        expect(currentDraft, isNotNull);
        final secondTempPath = currentDraft!.tempFilePath;
        expect(secondTempPath, isNot(firstTempPath));
        expect(storage.tempFiles.containsKey(firstTempPath), isFalse);
        expect(storage.tempFiles.containsKey(secondTempPath), isTrue);

        // Replace from gallery -> old temp discarded, new draft displayed.
        await tester.tap(find.text('استبدال'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('من المعرض'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();

        expect(currentDraft, isNotNull);
        expect(currentDraft!.originalFileName, 'gal_receipt.png');
        final thirdTempPath = currentDraft!.tempFilePath;
        expect(storage.tempFiles.containsKey(secondTempPath), isFalse);
        expect(storage.tempFiles.containsKey(thirdTempPath), isTrue);

        // Remove before posting -> discards temp file and returns to empty state.
        await tester.tap(find.text('إزالة'));
        await tester.pumpAndSettle();
        expect(currentDraft, isNull);
        expect(storage.tempFiles.containsKey(thirdTempPath), isFalse);
        expect(storage.committedFiles, isEmpty);
        expect(find.text('تصوير مستند'), findsOneWidget);
      },
    );

    testWidgets(
      'posted read-only mode renders thumbnail and preview only without edit/remove actions',
      (tester) async {
        final stagedPath = await storage.stageTempDocument(
          bytes: _syntheticPng(r: 15, g: 150, b: 120),
        );
        final relPath = await storage.commitTempDocument(
          tempFilePath: stagedPath,
        );
        final attachment = DocumentAttachment(
          id: 1,
          sourceType: DocumentSourceType.sale,
          sourceId: 10,
          documentType: DocumentType.saleDocument,
          relativePath: relPath,
          originalFileName: 'posted_sale.jpg',
          createdAt: DateTime(2026, 12, 4, 15, 0),
        );

        await tester.pumpWidget(
          _wrapRtlApp(
            Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: DocumentAttachmentField.posted(
                  attachment: attachment,
                  readBytesUseCase: ReadDocumentBytesUseCase(storage),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('document_attachment_thumbnail')),
          findsOneWidget,
        );
        expect(find.text('مستند فاتورة'), findsOneWidget);
        expect(find.text('posted_sale.jpg'), findsOneWidget);
        expect(find.text('معاينة'), findsOneWidget);
        expect(find.text('تعديل'), findsNothing);
        expect(find.text('استبدال'), findsNothing);
        expect(find.text('إزالة'), findsNothing);

        await tester.tap(find.text('معاينة'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsOneWidget);
      },
    );
  });

  group('MultiDocumentAttachmentField & Gallery Preview', () {
    testWidgets(
      'supports attaching multiple images, editing/removing drafts, and gallery paging',
      (tester) async {
        final camBytes = _syntheticPng(r: 200, g: 50, b: 50);
        final galleryBytes = _syntheticPng(r: 40, g: 160, b: 200);
        final picker = _FakeMediaPicker(
          <DocumentMediaSource, PickedDocumentMedia?>{
            DocumentMediaSource.camera: PickedDocumentMedia(
              bytes: camBytes,
              originalFileName: 'cam_doc.png',
              source: DocumentMediaSource.camera,
            ),
            DocumentMediaSource.gallery: PickedDocumentMedia(
              bytes: galleryBytes,
              originalFileName: 'gal_doc.png',
              source: DocumentMediaSource.gallery,
            ),
          },
        );

        var currentDrafts = const <PendingDocumentDraft>[];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              documentStorageProvider.overrideWith((ref) async => storage),
              documentImageProcessorProvider.overrideWithValue(
                const OfflineDocumentImageProcessor(useIsolate: false),
              ),
              documentMediaPickerProvider.overrideWithValue(picker),
            ],
            child: _wrapRtlApp(
              StatefulBuilder(
                builder: (context, setState) {
                  return Scaffold(
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: MultiDocumentAttachmentField(
                        documentType: DocumentType.expenseReceipt,
                        drafts: currentDrafts,
                        onDraftsChanged: (next) =>
                            setState(() => currentDrafts = next),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );

        expect(find.text('تصوير مستند'), findsOneWidget);
        expect(find.text('من المعرض'), findsOneWidget);

        // Attach 1st image from camera.
        await tester.tap(find.text('تصوير مستند'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();
        expect(currentDrafts, hasLength(1));
        expect(find.text('1 صورة'), findsOneWidget);

        // Attach 2nd image from gallery.
        await tester.tap(find.text('إضافة من المعرض'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();
        expect(currentDrafts, hasLength(2));
        expect(find.text('2 صورة'), findsOneWidget);

        // Tap first thumbnail -> opens gallery dialog with page indicator & controls.
        await tester.tap(find.byKey(const Key('draft_doc_thumbnail_0')));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);

        await tester.tap(find.text('التالي'));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);

        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();

        // Delete first draft -> 1 remaining.
        await tester.tap(find.byTooltip('حذف الصورة').first);
        await tester.pumpAndSettle();
        expect(currentDrafts, hasLength(1));
        expect(find.text('1 صورة'), findsOneWidget);
      },
    );

    test('PendingCameraRecoveryStore saves, consumes fresh entries, ignores expired ones, and clears', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'ssms_cam_recovery_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      Future<Directory> dirProvider() async => tempDir;
      final t0 = DateTime(2026, 12, 22, 10, 0);

      await PendingCameraRecoveryStore.save(
        route: '/stock/receipt',
        documentType: DocumentType.receiptSlip,
        directoryProvider: dirProvider,
        now: t0,
      );
      final consumed = await PendingCameraRecoveryStore.consumeIfFresh(
        directoryProvider: dirProvider,
        now: t0.add(const Duration(minutes: 2)),
      );
      expect(consumed, isNotNull);
      expect(consumed!.route, '/stock/receipt');
      expect(consumed.documentType, DocumentType.receiptSlip);

      // Second consume returns null because file was deleted.
      expect(
        await PendingCameraRecoveryStore.consumeIfFresh(
          directoryProvider: dirProvider,
          now: t0.add(const Duration(minutes: 3)),
        ),
        isNull,
      );

      // Expired entry is ignored.
      await PendingCameraRecoveryStore.save(
        route: '/stock/receipt',
        documentType: DocumentType.receiptSlip,
        directoryProvider: dirProvider,
        now: t0,
      );
      expect(
        await PendingCameraRecoveryStore.consumeIfFresh(
          maxAge: const Duration(minutes: 15),
          directoryProvider: dirProvider,
          now: t0.add(const Duration(minutes: 20)),
        ),
        isNull,
      );

      // Clear removes saved entry.
      await PendingCameraRecoveryStore.save(
        route: '/stock/receipt',
        documentType: DocumentType.receiptSlip,
        directoryProvider: dirProvider,
        now: t0,
      );
      await PendingCameraRecoveryStore.clear(directoryProvider: dirProvider);
      expect(
        await PendingCameraRecoveryStore.consumeIfFresh(
          directoryProvider: dirProvider,
          now: t0.add(const Duration(minutes: 1)),
        ),
        isNull,
      );
    });

    testWidgets(
      'MultiDocumentAttachmentField consumes recoveredCameraCaptureProvider matching documentType on mount',
      (tester) async {
        final storage = _InMemoryDocumentStorage();
        final sampleBytes = _syntheticPng();
        final currentDrafts = <PendingDocumentDraft>[];

        final container = ProviderContainer(
          overrides: [
            documentStorageProvider.overrideWith((ref) async => storage),
            documentImageProcessorProvider.overrideWithValue(
              const OfflineDocumentImageProcessor(useIsolate: false),
            ),
          ],
        );
        addTearDown(container.dispose);

        container
            .read(recoveredCameraCaptureProvider.notifier)
            .setCapture(
              RecoveredCameraCapture(
                documentType: DocumentType.receiptSlip,
                media: PickedDocumentMedia(
                  bytes: sampleBytes,
                  originalFileName: 'recovered.jpg',
                  source: DocumentMediaSource.camera,
                ),
              ),
            );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: _wrapRtlApp(
              Scaffold(
                body: MultiDocumentAttachmentField(
                  documentType: DocumentType.receiptSlip,
                  drafts: currentDrafts,
                  onDraftsChanged: (next) {
                    currentDrafts
                      ..clear()
                      ..addAll(next);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Provider cleared and scanner opened automatically with recovered photo.
        expect(container.read(recoveredCameraCaptureProvider), isNull);
        expect(find.text('اعتماد الصورة'), findsOneWidget);

        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();
        expect(currentDrafts, hasLength(1));
        expect(currentDrafts.single.originalFileName, 'recovered.jpg');
      },
    );
  });
}
