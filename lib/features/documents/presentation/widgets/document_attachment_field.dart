import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import 'document_preview_dialog.dart';

/// Reusable form field and read-only card for attaching, editing, replacing,
/// previewing, and removing (before posting) a single document image per
/// operation.
class DocumentAttachmentField extends StatefulWidget {
  const DocumentAttachmentField({
    required this.documentType,
    super.key,
    this.draft,
    this.onChanged,
    this.label = 'مستند مرفق (اختياري)',
    this.isRequired = false,
    this.helperText,
    this.errorText,
    this.enabled = true,
    this.mediaPicker,
    this.processUseCase,
    this.stageUseCase,
    this.discardUseCase,
    this.readBytesUseCase,
  }) : committedAttachment = null,
       isReadOnly = false;

  /// Read-only viewer variant for already-posted operations whose attached
  /// document cannot be edited or removed.
  const DocumentAttachmentField.posted({
    required DocumentAttachment attachment,
    super.key,
    this.label = 'المستند المرفق',
    this.readBytesUseCase,
  }) : committedAttachment = attachment,
       documentType = null,
       draft = null,
       onChanged = null,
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
  final PendingDocumentDraft? draft;
  final DocumentAttachment? committedAttachment;
  final ValueChanged<PendingDocumentDraft?>? onChanged;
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
  State<DocumentAttachmentField> createState() =>
      _DocumentAttachmentFieldState();
}

class _DocumentAttachmentFieldState extends State<DocumentAttachmentField> {
  Uint8List? _thumbnailBytes;
  Uint8List? _sessionSourceBytes;
  DocumentEditParams _sessionEditParams = DocumentEditParams.identity;
  bool _isLoading = false;
  String? _localError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _syncAttachedBytes();
  }

  @override
  void didUpdateWidget(covariant DocumentAttachmentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPath =
        oldWidget.draft?.tempFilePath ??
        oldWidget.committedAttachment?.relativePath;
    final newPath =
        widget.draft?.tempFilePath ?? widget.committedAttachment?.relativePath;
    if (oldPath != newPath) {
      if (newPath == null) {
        _thumbnailBytes = null;
        _sessionSourceBytes = null;
        _sessionEditParams = DocumentEditParams.identity;
      }
      _syncAttachedBytes();
    }
  }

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

  Future<void> _syncAttachedBytes() async {
    final targetPath =
        widget.draft?.tempFilePath ?? widget.committedAttachment?.relativePath;
    if (targetPath == null) return;

    final gen = ++_loadGeneration;
    setState(() => _isLoading = true);
    try {
      final readBytes = await _resolveReadBytesUseCase();
      final bytes = await readBytes(targetPath);
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _thumbnailBytes = bytes;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _pickAndEdit(DocumentMediaSource source) async {
    if (!widget.enabled || widget.isReadOnly || _isLoading) return;
    setState(() {
      _isLoading = true;
      _localError = null;
    });

    try {
      final picker = _resolveMediaPicker();
      final picked = await picker.pickDocument(source, context: context);
      if (!mounted || picked == null) return;

      await _openScannerForBytes(
        bytes: picked.bytes,
        originalFileName: picked.originalFileName,
        initialParams: DocumentEditParams.identity,
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _localError = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _editCurrentDraft() async {
    final draft = widget.draft;
    if (!widget.enabled || widget.isReadOnly || draft == null) return;

    Uint8List? bytesToEdit = _sessionSourceBytes ?? _thumbnailBytes;
    if (bytesToEdit == null) {
      final readBytes = await _resolveReadBytesUseCase();
      bytesToEdit = await readBytes(draft.tempFilePath);
    }
    if (!mounted) return;
    if (bytesToEdit == null || bytesToEdit.isEmpty) {
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
      return;
    }

    await _openScannerForBytes(
      bytes: bytesToEdit,
      originalFileName: draft.originalFileName,
      initialParams: _sessionSourceBytes != null
          ? _sessionEditParams
          : DocumentEditParams.identity,
    );
  }

  Future<void> _openScannerForBytes({
    required Uint8List bytes,
    required String? originalFileName,
    required DocumentEditParams initialParams,
  }) async {
    final docType = widget.documentType;
    if (docType == null) return;

    final previousDraft = widget.draft;
    final result = await DocumentScannerEditorScreen.open(
      context,
      initialBytes: bytes,
      documentType: docType,
      originalFileName: originalFileName,
      initialParams: initialParams,
      mediaPicker: widget.mediaPicker,
      processUseCase: widget.processUseCase,
      stageUseCase: widget.stageUseCase,
    );
    if (!mounted || result == null) return;

    if (previousDraft != null &&
        previousDraft.tempFilePath != result.draft.tempFilePath) {
      await _discardSilently(previousDraft.tempFilePath);
    }

    if (!mounted) return;
    setState(() {
      _thumbnailBytes = result.processedBytes;
      _sessionSourceBytes = result.sourceBytes;
      _sessionEditParams = result.editParams;
      _localError = null;
    });
    widget.onChanged?.call(result.draft);
  }

  Future<void> _chooseReplacementSource() async {
    if (!widget.enabled || widget.isReadOnly) return;
    final chosen = await showModalBottomSheet<DocumentMediaSource>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.cardRadiusLarge),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: AppSpacing.pagePadding,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('استبدال المستند', style: AppTypography.titleLarge),
                const SizedBox(height: AppSpacing.md),
                SecondaryButton(
                  label: 'تصوير مستند',
                  icon: LucideIcons.camera,
                  isFullWidth: true,
                  onPressed: () =>
                      Navigator.of(sheetContext)
                          .pop(DocumentMediaSource.camera),
                ),
                const SizedBox(height: AppSpacing.sm),
                SecondaryButton(
                  label: 'من المعرض',
                  icon: LucideIcons.image,
                  isFullWidth: true,
                  onPressed: () =>
                      Navigator.of(sheetContext)
                          .pop(DocumentMediaSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted || chosen == null) return;
    await _pickAndEdit(chosen);
  }

  Future<void> _removePendingDraft() async {
    final draft = widget.draft;
    if (!widget.enabled || widget.isReadOnly || draft == null) return;

    await _discardSilently(draft.tempFilePath);
    if (!mounted) return;
    setState(() {
      _thumbnailBytes = null;
      _sessionSourceBytes = null;
      _sessionEditParams = DocumentEditParams.identity;
      _localError = null;
    });
    widget.onChanged?.call(null);
  }

  Future<void> _discardSilently(String tempFilePath) async {
    try {
      final discard = await _resolveDiscardUseCase();
      await discard(tempFilePath);
    } catch (_) {
      // Best-effort cleanup of temp draft file.
    }
  }

  Future<void> _openPreviewModal() async {
    var bytes = _thumbnailBytes;
    final path =
        widget.draft?.tempFilePath ?? widget.committedAttachment?.relativePath;
    if (bytes == null && path != null) {
      final readBytes = await _resolveReadBytesUseCase();
      bytes = await readBytes(path);
    }
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _localError = AppErrorMessages.documentStorageFailed);
      return;
    }

    final docType =
        widget.draft?.documentType ?? widget.committedAttachment?.documentType;
    final fileName =
        widget.draft?.originalFileName ??
        widget.committedAttachment?.originalFileName;

    await DocumentPreviewDialog.show(
      context,
      bytes: bytes,
      title: docType?.arabicLabel ?? 'معاينة المستند',
      subtitle: fileName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayError = widget.errorText ?? _localError;
    final hasAttachment =
        widget.draft != null || widget.committedAttachment != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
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
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        AppCard(
          borderColor: displayError != null
              ? AppColors.error
              : AppColors.border,
          child: hasAttachment ? _buildAttachedContent() : _buildEmptyContent(),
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

  Widget _buildEmptyContent() {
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
            'لا يوجد مستند مرفق',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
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
                LucideIcons.fileImage,
                size: 18,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                'صوّر المستند أو اختر صورة من المعرض مع قص وتصحيح المنظور دون إنترنت',
                style: AppTypography.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: 'تصوير مستند',
                icon: LucideIcons.camera,
                isFullWidth: true,
                onPressed: widget.enabled
                    ? () => _pickAndEdit(DocumentMediaSource.camera)
                    : null,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: SecondaryButton(
                label: 'من المعرض',
                icon: LucideIcons.image,
                isFullWidth: true,
                onPressed: widget.enabled
                    ? () => _pickAndEdit(DocumentMediaSource.gallery)
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAttachedContent() {
    final docType =
        widget.draft?.documentType ?? widget.committedAttachment!.documentType;
    final fileName =
        widget.draft?.originalFileName ??
        widget.committedAttachment?.originalFileName ??
        'مستند مرفق';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              key: const Key('document_attachment_thumbnail'),
              onTap: _openPreviewModal,
              borderRadius: BorderRadius.circular(AppSpacing.sm),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.neutralSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.sm),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: _isLoading
                    ? const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : _thumbnailBytes != null
                    ? Image.memory(
                        _thumbnailBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : const Icon(
                        LucideIcons.fileImage,
                        size: 28,
                        color: AppColors.textSecondary,
                      ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  SemanticBadge(
                    label: docType.arabicLabel,
                    icon: LucideIcons.fileImage,
                    tone: widget.isReadOnly
                        ? SemanticTone.success
                        : SemanticTone.info,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    fileName,
                    style: AppTypography.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.isReadOnly
                        ? 'مستند معتمد محفوظ محلياً'
                        : 'جاهز للاعتماد مع العملية',
                    style: AppTypography.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            SecondaryButton(
              label: 'معاينة',
              icon: LucideIcons.eye,
              onPressed: _openPreviewModal,
            ),
            if (!widget.isReadOnly) ...[
              SecondaryButton(
                label: 'تعديل',
                icon: LucideIcons.pencil,
                onPressed: widget.enabled ? _editCurrentDraft : null,
              ),
              SecondaryButton(
                label: 'استبدال',
                icon: LucideIcons.refreshCw,
                onPressed: widget.enabled ? _chooseReplacementSource : null,
              ),
              DangerButton(
                label: 'إزالة',
                icon: LucideIcons.trash2,
                onPressed: widget.enabled ? _removePendingDraft : null,
              ),
            ],
          ],
        ),
      ],
    );
  }
}
