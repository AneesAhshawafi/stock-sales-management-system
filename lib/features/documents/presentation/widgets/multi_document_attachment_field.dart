import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/app_buttons.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/app_card.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/semantic_badge.dart';

import '../../domain/entities/document_attachment.dart';
import '../../domain/entities/document_edit_params.dart';
import '../../domain/entities/document_type.dart';
import '../../domain/entities/pending_document_draft.dart';
import '../../domain/usecases/discard_temp_document_usecase.dart';
import '../../domain/usecases/process_document_image_usecase.dart';
import '../../domain/usecases/read_document_bytes_usecase.dart';
import '../../domain/usecases/stage_temporary_document_usecase.dart';
import '../screens/document_scanner_editor_screen.dart';
import '../services/document_media_picker.dart';
import '../services/pending_camera_recovery_store.dart';
import 'document_preview_dialog.dart';

/// Reusable form field and read-only gallery card for attaching, editing,
/// previewing, and removing an unlimited number of scanned document images per
/// operation.
class MultiDocumentAttachmentField extends StatefulWidget {
  const MultiDocumentAttachmentField({
    required this.documentType,
    super.key,
    this.drafts = const <PendingDocumentDraft>[],
    this.onDraftsChanged,
    this.existingAttachments = const <DocumentAttachment>[],
    this.removedAttachmentIds = const <int>{},
    this.onToggleRemoveExisting,
    this.label = 'المستندات المرفقة (اختياري)',
    this.isRequired = false,
    this.helperText,
    this.errorText,
    this.enabled = true,
    this.mediaPicker,
    this.processUseCase,
    this.stageUseCase,
    this.discardUseCase,
    this.readBytesUseCase,
  }) : isReadOnly = false;

  /// Read-only gallery viewer for posted operations.
  const MultiDocumentAttachmentField.posted({
    required List<DocumentAttachment> attachments,
    super.key,
    this.label = 'المستندات المرفقة',
    this.readBytesUseCase,
  }) : existingAttachments = attachments,
       drafts = const <PendingDocumentDraft>[],
       removedAttachmentIds = const <int>{},
       onDraftsChanged = null,
       onToggleRemoveExisting = null,
       documentType = null,
       isRequired = false,
       helperText = null,
       errorText = null,
       enabled = false,
       isReadOnly = true,
       mediaPicker = null,
       processUseCase = null,
       stageUseCase = null,
       discardUseCase = null;

  final DocumentType? documentType;
  final List<PendingDocumentDraft> drafts;
  final ValueChanged<List<PendingDocumentDraft>>? onDraftsChanged;
  final List<DocumentAttachment> existingAttachments;
  final Set<int> removedAttachmentIds;
  final ValueChanged<int>? onToggleRemoveExisting;
  final String label;
  final bool isRequired;
  final String? helperText;
  final String? errorText;
  final bool enabled;
  final bool isReadOnly;

  final DocumentMediaPicker? mediaPicker;
  final ProcessDocumentImageUseCase? processUseCase;
  final StageTemporaryDocumentUseCase? stageUseCase;
  final DiscardTempDocumentUseCase? discardUseCase;
  final ReadDocumentBytesUseCase? readBytesUseCase;

  @override
  State<MultiDocumentAttachmentField> createState() =>
      _MultiDocumentAttachmentFieldState();
}

class _MultiDocumentAttachmentFieldState
    extends State<MultiDocumentAttachmentField> {
  final Map<String, Uint8List> _bytesByPath = <String, Uint8List>{};
  final Map<String, ({Uint8List sourceBytes, DocumentEditParams editParams})>
  _sessionEditStateByTempPath =
      <String, ({Uint8List sourceBytes, DocumentEditParams editParams})>{};
  final Set<String> _loadingPaths = <String>{};
  String? _localError;

  @override
  void initState() {
    super.initState();
    _syncBytesForAllPaths();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeRecoveredCameraCaptureIfAny();
    });
  }

  Future<void> _consumeRecoveredCameraCaptureIfAny() async {
    if (!mounted || !widget.enabled || widget.isReadOnly) return;
    final docType = widget.documentType;
    if (docType == null) return;

    RecoveredCameraCapture? recovered;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final pending = container.read(recoveredCameraCaptureProvider);
      if (pending != null && pending.documentType == docType) {
        recovered = pending;
        container.read(recoveredCameraCaptureProvider.notifier).clear();
      }
    } catch (_) {
      return;
    }

    if (recovered == null || !mounted) return;
    await _openScannerForPicked(recovered.media, docType);
  }

  Future<void> _openScannerForPicked(
    PickedDocumentMedia picked,
    DocumentType docType,
  ) async {
    final result = await DocumentScannerEditorScreen.open(
      context,
      initialBytes: picked.bytes,
      documentType: docType,
      originalFileName: picked.originalFileName,
      initialParams: DocumentEditParams.identity,
      mediaPicker: widget.mediaPicker,
      processUseCase: widget.processUseCase,
      stageUseCase: widget.stageUseCase,
    );
    if (!mounted || result == null) return;

    setState(() {
      _bytesByPath[result.draft.tempFilePath] = result.processedBytes;
      _sessionEditStateByTempPath[result.draft.tempFilePath] = (
        sourceBytes: result.sourceBytes,
        editParams: result.editParams,
      );
      _localError = null;
    });
    widget.onDraftsChanged?.call(
      List<PendingDocumentDraft>.unmodifiable(<PendingDocumentDraft>[
        ...widget.drafts,
        result.draft,
      ]),
    );
  }

  @override
  void didUpdateWidget(covariant MultiDocumentAttachmentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBytesForAllPaths();
  }

  List<String> get _allPaths => <String>[
    ...widget.existingAttachments.map((a) => a.relativePath),
    ...widget.drafts.map((d) => d.tempFilePath),
  ];

  DocumentMediaPicker _resolveMediaPicker() {
    if (widget.mediaPicker != null) return widget.mediaPicker!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(documentMediaPickerProvider);
  }

  Future<ReadDocumentBytesUseCase> _resolveReadBytesUseCase() async {
    if (widget.readBytesUseCase != null) return widget.readBytesUseCase!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(readDocumentBytesUseCaseProvider.future);
  }

  Future<DiscardTempDocumentUseCase> _resolveDiscardUseCase() async {
    if (widget.discardUseCase != null) return widget.discardUseCase!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(discardTempDocumentUseCaseProvider.future);
  }

  Future<void> _syncBytesForAllPaths() async {
    final paths = _allPaths.toSet();
    _bytesByPath.removeWhere((key, _) => !paths.contains(key));
    _sessionEditStateByTempPath.removeWhere(
      (key, _) => !widget.drafts.any((d) => d.tempFilePath == key),
    );

    final missing = paths
        .where(
          (p) => !_bytesByPath.containsKey(p) && !_loadingPaths.contains(p),
        )
        .toList();
    if (missing.isEmpty) return;

    setState(() => _loadingPaths.addAll(missing));
    try {
      final readBytes = await _resolveReadBytesUseCase();
      for (final path in missing) {
        try {
          final loaded = await readBytes(path);
          if (!mounted) return;
          if (loaded != null && loaded.isNotEmpty) {
            _bytesByPath[path] = loaded;
          }
        } catch (_) {
          // Ignore individual read error until user interacts with item.
        } finally {
          _loadingPaths.remove(path);
        }
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingPaths.removeAll(missing));
    }
  }

  Future<void> _pickAndAdd(DocumentMediaSource source) async {
    if (!widget.enabled || widget.isReadOnly) return;
    setState(() => _localError = null);
    final docType = widget.documentType;
    final shouldTrackCamera =
        source == DocumentMediaSource.camera && docType != null;
    var savedMarker = false;
    try {
      if (shouldTrackCamera) {
        try {
          final route = GoRouterState.of(context).uri.toString();
          if (route.isNotEmpty) {
            await PendingCameraRecoveryStore.save(
              route: route,
              documentType: docType,
            );
            savedMarker = true;
          }
        } catch (_) {
          // Safe fallback when mounted outside GoRouter (e.g. isolated tests).
        }
      }

      final picker = _resolveMediaPicker();
      PickedDocumentMedia? picked;
      try {
        picked = await picker.pickDocument(source);
      } finally {
        if (savedMarker) {
          unawaited(PendingCameraRecoveryStore.clear());
        }
      }
      if (!mounted || picked == null) return;

      if (docType == null) return;
      await _openScannerForPicked(picked, docType);
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _localError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
    }
  }

  Future<void> _editDraftAt(int index) async {
    if (!widget.enabled || widget.isReadOnly) return;
    if (index < 0 || index >= widget.drafts.length) return;
    final draft = widget.drafts[index];
    final docType = widget.documentType;
    if (docType == null) return;

    final session = _sessionEditStateByTempPath[draft.tempFilePath];
    var bytesToEdit = session?.sourceBytes ?? _bytesByPath[draft.tempFilePath];
    if (bytesToEdit == null) {
      final readBytes = await _resolveReadBytesUseCase();
      bytesToEdit = await readBytes(draft.tempFilePath);
    }
    if (!mounted) return;
    if (bytesToEdit == null || bytesToEdit.isEmpty) {
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
      return;
    }

    final result = await DocumentScannerEditorScreen.open(
      context,
      initialBytes: bytesToEdit,
      documentType: docType,
      originalFileName: draft.originalFileName,
      initialParams: session?.editParams ?? DocumentEditParams.identity,
      mediaPicker: widget.mediaPicker,
      processUseCase: widget.processUseCase,
      stageUseCase: widget.stageUseCase,
    );
    if (!mounted || result == null) return;

    if (result.draft.tempFilePath != draft.tempFilePath) {
      await _discardSilently(draft.tempFilePath);
    }
    if (!mounted) return;

    setState(() {
      _bytesByPath.remove(draft.tempFilePath);
      _sessionEditStateByTempPath.remove(draft.tempFilePath);
      _bytesByPath[result.draft.tempFilePath] = result.processedBytes;
      _sessionEditStateByTempPath[result.draft.tempFilePath] = (
        sourceBytes: result.sourceBytes,
        editParams: result.editParams,
      );
      _localError = null;
    });
    final updated = List<PendingDocumentDraft>.of(widget.drafts);
    updated[index] = result.draft;
    widget.onDraftsChanged?.call(
      List<PendingDocumentDraft>.unmodifiable(updated),
    );
  }

  Future<void> _removeDraftAt(int index) async {
    if (!widget.enabled || widget.isReadOnly) return;
    if (index < 0 || index >= widget.drafts.length) return;
    final draft = widget.drafts[index];
    await _discardSilently(draft.tempFilePath);
    if (!mounted) return;

    setState(() {
      _bytesByPath.remove(draft.tempFilePath);
      _sessionEditStateByTempPath.remove(draft.tempFilePath);
      _localError = null;
    });
    final updated = List<PendingDocumentDraft>.of(widget.drafts)
      ..removeAt(index);
    widget.onDraftsChanged?.call(
      List<PendingDocumentDraft>.unmodifiable(updated),
    );
  }

  Future<void> _discardSilently(String tempFilePath) async {
    try {
      final discard = await _resolveDiscardUseCase();
      await discard(tempFilePath);
    } catch (_) {
      // Best-effort cleanup of temp draft file.
    }
  }

  Future<void> _openGalleryAt(int targetGlobalIndex) async {
    final readBytes = await _resolveReadBytesUseCase();
    final items = <DocumentPreviewItem>[];
    var mappedInitialIndex = 0;
    var currentSourceIndex = 0;

    for (final existing in widget.existingAttachments) {
      final bytes =
          _bytesByPath[existing.relativePath] ??
          await readBytes(existing.relativePath);
      if (bytes != null && bytes.isNotEmpty) {
        _bytesByPath[existing.relativePath] = bytes;
        if (currentSourceIndex == targetGlobalIndex) {
          mappedInitialIndex = items.length;
        }
        items.add(
          DocumentPreviewItem(
            bytes: bytes,
            title: existing.documentType.arabicLabel,
            subtitle: existing.originalFileName,
          ),
        );
      }
      currentSourceIndex++;
    }

    for (final draft in widget.drafts) {
      final bytes =
          _bytesByPath[draft.tempFilePath] ??
          await readBytes(draft.tempFilePath);
      if (bytes != null && bytes.isNotEmpty) {
        _bytesByPath[draft.tempFilePath] = bytes;
        if (currentSourceIndex == targetGlobalIndex) {
          mappedInitialIndex = items.length;
        }
        items.add(
          DocumentPreviewItem(
            bytes: bytes,
            title: draft.documentType.arabicLabel,
            subtitle: draft.originalFileName,
          ),
        );
      }
      currentSourceIndex++;
    }

    if (!mounted) return;
    if (items.isEmpty) {
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
      return;
    }

    await DocumentPreviewDialog.showGallery(
      context,
      items: items,
      initialIndex: mappedInitialIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayError = widget.errorText ?? _localError;
    final activeExistingCount = widget.existingAttachments
        .where((a) => !widget.removedAttachmentIds.contains(a.id))
        .length;
    final totalActiveCount = activeExistingCount + widget.drafts.length;
    final hasAnyEntries =
        widget.existingAttachments.isNotEmpty || widget.drafts.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(widget.label, style: AppTypography.titleSmall),
            ),
            if (widget.isRequired) ...[
              const SizedBox(width: AppSpacing.xs),
              Text(
                '*',
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (totalActiveCount > 0) ...[
              const SizedBox(width: AppSpacing.sm),
              SemanticBadge(
                label: '$totalActiveCount صورة',
                icon: LucideIcons.images,
                tone: widget.isReadOnly
                    ? SemanticTone.success
                    : SemanticTone.info,
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          borderColor: displayError != null
              ? AppColors.error
              : AppColors.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!hasAnyEntries)
                _buildEmptyState()
              else
                _buildThumbnailsList(),
              if (!widget.isReadOnly) ...[
                if (hasAnyEntries) const SizedBox(height: AppSpacing.md),
                _buildAddButtons(hasExisting: hasAnyEntries),
              ],
            ],
          ),
        ),
        if (displayError != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            displayError,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.error,
              fontWeight: FontWeight.w500,
            ),
          ),
        ] else if (widget.helperText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(widget.helperText!, style: AppTypography.bodySmall),
        ],
      ],
    );
  }

  Widget _buildEmptyState() {
    if (widget.isReadOnly) {
      return Row(
        children: [
          const Icon(
            LucideIcons.fileImage,
            size: 20,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            'لا توجد مستندات مرفقة',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primarySurface,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
            ),
            alignment: Alignment.center,
            child: const Icon(
              LucideIcons.images,
              size: 18,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              'يمكنك إرفاق صورة أو أكثر من الكاميرا أو المعرض مع القص والتعديل دون إنترنت',
              style: AppTypography.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddButtons({required bool hasExisting}) {
    return Row(
      children: [
        Expanded(
          child: SecondaryButton(
            label: hasExisting ? 'إضافة بالكاميرا' : 'تصوير مستند',
            icon: LucideIcons.camera,
            isFullWidth: true,
            onPressed: widget.enabled
                ? () => _pickAndAdd(DocumentMediaSource.camera)
                : null,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: SecondaryButton(
            label: hasExisting ? 'إضافة من المعرض' : 'من المعرض',
            icon: LucideIcons.image,
            isFullWidth: true,
            onPressed: widget.enabled
                ? () => _pickAndAdd(DocumentMediaSource.gallery)
                : null,
          ),
        ),
      ],
    );
  }

  Widget _buildThumbnailsList() {
    final cards = <Widget>[];
    var globalIndex = 0;

    for (final existing in widget.existingAttachments) {
      final indexForTap = globalIndex++;
      final isMarkedRemoved = widget.removedAttachmentIds.contains(existing.id);
      cards.add(
        _AttachmentThumbnailCard(
          key: Key('existing_doc_card_${existing.id}'),
          previewKey: Key('existing_doc_thumbnail_${existing.id}'),
          bytes: _bytesByPath[existing.relativePath],
          isLoading: _loadingPaths.contains(existing.relativePath),
          title: existing.originalFileName ?? existing.documentType.arabicLabel,
          subtitle: existing.originalFileName != null
              ? existing.documentType.arabicLabel
              : null,
          isExisting: true,
          isMarkedRemoved: isMarkedRemoved,
          isReadOnly: widget.isReadOnly,
          enabled: widget.enabled,
          onTapPreview: () => _openGalleryAt(indexForTap),
          onRemoveOrToggle: widget.onToggleRemoveExisting == null
              ? null
              : () => widget.onToggleRemoveExisting!(existing.id),
        ),
      );
    }

    for (var i = 0; i < widget.drafts.length; i++) {
      final indexForTap = globalIndex++;
      final draft = widget.drafts[i];
      cards.add(
        _AttachmentThumbnailCard(
          key: Key('draft_doc_card_$i'),
          previewKey: Key('draft_doc_thumbnail_$i'),
          bytes: _bytesByPath[draft.tempFilePath],
          isLoading: _loadingPaths.contains(draft.tempFilePath),
          title: draft.originalFileName ?? draft.documentType.arabicLabel,
          subtitle: draft.originalFileName != null
              ? draft.documentType.arabicLabel
              : null,
          isExisting: false,
          isMarkedRemoved: false,
          isReadOnly: widget.isReadOnly,
          enabled: widget.enabled,
          onTapPreview: () => _openGalleryAt(indexForTap),
          onEditDraft: () => _editDraftAt(i),
          onRemoveOrToggle: () => _removeDraftAt(i),
        ),
      );
    }

    return SizedBox(
      height: 164,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
        itemBuilder: (_, index) => cards[index],
      ),
    );
  }
}

class _AttachmentThumbnailCard extends StatelessWidget {
  const _AttachmentThumbnailCard({
    required this.previewKey,
    required this.bytes,
    required this.isLoading,
    required this.title,
    required this.isExisting,
    required this.isMarkedRemoved,
    required this.isReadOnly,
    required this.enabled,
    required this.onTapPreview,
    super.key,
    this.subtitle,
    this.onEditDraft,
    this.onRemoveOrToggle,
  });

  final Key previewKey;

  final Uint8List? bytes;
  final bool isLoading;
  final String title;
  final String? subtitle;
  final bool isExisting;
  final bool isMarkedRemoved;
  final bool isReadOnly;
  final bool enabled;
  final VoidCallback onTapPreview;
  final VoidCallback? onEditDraft;
  final VoidCallback? onRemoveOrToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: isMarkedRemoved
            ? AppColors.errorSurface
            : AppColors.neutralSurface,
        borderRadius: BorderRadius.circular(AppSpacing.sm),
        border: Border.all(
          color: isMarkedRemoved ? AppColors.error : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              key: previewKey,
              onTap: onTapPreview,
              borderRadius: BorderRadius.circular(AppSpacing.xs),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.xs),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (isLoading)
                      const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else if (bytes != null)
                      Opacity(
                        opacity: isMarkedRemoved ? 0.35 : 1.0,
                        child: Image.memory(
                          bytes!,
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                        ),
                      )
                    else
                      const Center(
                        child: Icon(
                          LucideIcons.fileImage,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    if (isMarkedRemoved)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'سيُحذف',
                            style: AppTypography.bodySmall.copyWith(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            style: AppTypography.bodySmall.copyWith(fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: AppTypography.labelSmall.copyWith(
                fontSize: 10,
                color: AppColors.primary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          if (!isReadOnly) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (!isExisting && onEditDraft != null)
                  IconButton(
                    tooltip: 'تعديل الصورة',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(LucideIcons.pencil, size: 15),
                    onPressed: enabled ? onEditDraft : null,
                  )
                else
                  const SizedBox(width: 28),
                if (onRemoveOrToggle != null)
                  IconButton(
                    tooltip: isMarkedRemoved ? 'استعادة الصورة' : 'حذف الصورة',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      isMarkedRemoved ? LucideIcons.undo2 : LucideIcons.trash2,
                      size: 15,
                      color: isMarkedRemoved
                          ? AppColors.primary
                          : AppColors.error,
                    ),
                    onPressed: enabled ? onRemoveOrToggle : null,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
