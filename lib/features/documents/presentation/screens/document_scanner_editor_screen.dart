import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/motion_state_switcher.dart';

import '../../domain/entities/document_edit_params.dart';
import '../../domain/entities/document_type.dart';
import '../../domain/entities/pending_document_draft.dart';
import '../../domain/usecases/process_document_image_usecase.dart';
import '../../domain/usecases/stage_temporary_document_usecase.dart';
import '../services/document_media_picker.dart';
import '../widgets/document_crop_overlay.dart';

/// Result returned when the user approves an edited document inside
/// [DocumentScannerEditorScreen].
class DocumentScannerResult {
  const DocumentScannerResult({
    required this.draft,
    required this.processedBytes,
    required this.sourceBytes,
    required this.editParams,
  });

  final PendingDocumentDraft draft;
  final Uint8List processedBytes;
  final Uint8List sourceBytes;
  final DocumentEditParams editParams;
}

/// Neutral (`#1E293B`) 100% offline document scanner & editor featuring:
/// - Interactive 4-corner draggable perspective cropper
/// - 90° / 180° / 270° quick rotation + custom fine-angle slider
/// - Brightness & contrast adjustment sliders
/// - Reset to original (`إعادة الأصل`)
/// - Retake / Re-pick (`إعادة التصوير` / `اختيار صورة أخرى`)
/// - Live processed preview step before approval (`معاينة`)
/// - Approve (`اعتماد الصورة`) and Cancel (`إلغاء`)
class DocumentScannerEditorScreen extends StatefulWidget {
  const DocumentScannerEditorScreen({
    required this.initialBytes,
    required this.documentType,
    super.key,
    this.originalFileName,
    this.initialParams = DocumentEditParams.identity,
    this.mediaPicker,
    this.processUseCase,
    this.stageUseCase,
  });

  final Uint8List initialBytes;
  final DocumentType documentType;
  final String? originalFileName;
  final DocumentEditParams initialParams;
  final DocumentMediaPicker? mediaPicker;
  final ProcessDocumentImageUseCase? processUseCase;
  final StageTemporaryDocumentUseCase? stageUseCase;

  /// Navigates to [DocumentScannerEditorScreen] and resolves to a
  /// [DocumentScannerResult] on approval or `null` when cancelled.
  static Future<DocumentScannerResult?> open(
    BuildContext context, {
    required Uint8List initialBytes,
    required DocumentType documentType,
    String? originalFileName,
    DocumentEditParams initialParams = DocumentEditParams.identity,
    DocumentMediaPicker? mediaPicker,
    ProcessDocumentImageUseCase? processUseCase,
    StageTemporaryDocumentUseCase? stageUseCase,
  }) {
    return Navigator.of(context).push<DocumentScannerResult>(
      MaterialPageRoute<DocumentScannerResult>(
        fullscreenDialog: true,
        builder: (_) => DocumentScannerEditorScreen(
          initialBytes: initialBytes,
          documentType: documentType,
          originalFileName: originalFileName,
          initialParams: initialParams,
          mediaPicker: mediaPicker,
          processUseCase: processUseCase,
          stageUseCase: stageUseCase,
        ),
      ),
    );
  }

  @override
  State<DocumentScannerEditorScreen> createState() =>
      _DocumentScannerEditorScreenState();
}

class _DocumentScannerEditorScreenState
    extends State<DocumentScannerEditorScreen> {
  static const Color _canvasSurface = Color(0xFF0F172A);
  static const Color _panelSurface = AppColors.textPrimary; // #1E293B
  static const Color _panelBorder = Color(0xFF334155);

  late Uint8List _sourceBytes;
  String? _originalFileName;
  late DocumentEditParams _params;

  bool _isPreviewMode = false;
  bool _isProcessing = false;
  bool _isApproving = false;
  bool _isRepicking = false;
  Uint8List? _previewBytes;
  DocumentEditParams? _previewParams;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _sourceBytes = widget.initialBytes;
    _originalFileName = widget.originalFileName;
    _params = widget.initialParams;
  }

  DocumentMediaPicker _resolveMediaPicker() {
    if (widget.mediaPicker != null) return widget.mediaPicker!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(documentMediaPickerProvider);
  }

  ProcessDocumentImageUseCase _resolveProcessUseCase() {
    if (widget.processUseCase != null) return widget.processUseCase!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(processDocumentImageUseCaseProvider);
  }

  Future<StageTemporaryDocumentUseCase> _resolveStageUseCase() async {
    if (widget.stageUseCase != null) return widget.stageUseCase!;
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(stageTemporaryDocumentUseCaseProvider.future);
  }

  void _updateParams(DocumentEditParams next) {
    setState(() {
      _params = next;
      _errorMessage = null;
      if (_previewParams != next) {
        _previewBytes = null;
      }
    });
  }

  void _resetToOriginal() {
    setState(() {
      _params = DocumentEditParams.identity;
      _isPreviewMode = false;
      _previewBytes = null;
      _previewParams = null;
      _errorMessage = null;
    });
  }

  Future<void> _repickFrom(DocumentMediaSource source) async {
    if (_isProcessing || _isApproving || _isRepicking) return;
    setState(() => _isRepicking = true);
    try {
      final picker = _resolveMediaPicker();
      final picked = await picker.pickDocument(source, context: context);
      if (!mounted || picked == null) return;
      setState(() {
        _sourceBytes = picked.bytes;
        _originalFileName = picked.originalFileName;
        _params = DocumentEditParams.identity;
        _isPreviewMode = false;
        _previewBytes = null;
        _previewParams = null;
        _errorMessage = null;
      });
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() => _errorMessage = failure.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = AppErrorMessages.documentStorageFailed);
    } finally {
      if (mounted) {
        setState(() => _isRepicking = false);
      }
    }
  }

  Future<Uint8List?> _ensureProcessedBytes() async {
    final cached = _previewBytes;
    if (cached != null && _previewParams == _params) {
      return cached;
    }

    setState(() {
      _isProcessing = true;
      _errorMessage = null;
    });

    try {
      final process = _resolveProcessUseCase();
      final bytes = await process(sourceBytes: _sourceBytes, params: _params);
      if (!mounted) return null;
      setState(() {
        _previewBytes = bytes;
        _previewParams = _params;
        _isProcessing = false;
      });
      return bytes;
    } on AppFailure catch (failure) {
      if (!mounted) return null;
      setState(() {
        _isProcessing = false;
        _errorMessage = failure.message;
      });
      return null;
    } catch (_) {
      if (!mounted) return null;
      setState(() {
        _isProcessing = false;
        _errorMessage = AppErrorMessages.documentStorageFailed;
      });
      return null;
    }
  }

  Future<void> _enterPreviewMode() async {
    if (_isProcessing || _isApproving) return;
    final processed = await _ensureProcessedBytes();
    if (!mounted || processed == null) return;
    setState(() {
      _isPreviewMode = true;
    });
  }

  Future<void> _approveDocument() async {
    if (_isProcessing || _isApproving) return;
    setState(() {
      _isApproving = true;
      _errorMessage = null;
    });

    try {
      final processed = await _ensureProcessedBytes();
      if (!mounted || processed == null) {
        if (mounted) setState(() => _isApproving = false);
        return;
      }

      final stageUseCase = await _resolveStageUseCase();
      final draft = await stageUseCase(
        bytes: processed,
        documentType: widget.documentType,
        originalFileName: _originalFileName,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        DocumentScannerResult(
          draft: draft,
          processedBytes: processed,
          sourceBytes: _sourceBytes,
          editParams: _params,
        ),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isApproving = false;
        _errorMessage = failure.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isApproving = false;
        _errorMessage = AppErrorMessages.documentStorageFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _isProcessing || _isApproving;
    final cornerError = _params.corners.validate();

    return Scaffold(
      backgroundColor: _panelSurface,
      appBar: AppBar(
        backgroundColor: _panelSurface,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const Border(bottom: BorderSide(color: _panelBorder, width: 1)),
        leading: IconButton(
          tooltip: 'إلغاء',
          onPressed: busy ? null : () => Navigator.of(context).pop(),
          icon: const Icon(LucideIcons.x, color: Colors.white),
        ),
        title: Text(
          _isPreviewMode ? 'معاينة المستند' : 'تحرير المستند',
          style: AppTypography.titleLarge.copyWith(color: Colors.white),
        ),
        actions: [
          TextButton.icon(
            onPressed: busy ? null : _resetToOriginal,
            icon: const Icon(
              LucideIcons.refreshCcw,
              size: 16,
              color: Colors.white,
            ),
            label: Text(
              'إعادة الأصل',
              style: AppTypography.labelMedium.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorMessage != null || cornerError != null)
            Container(
              color: AppColors.error,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                _errorMessage ?? cornerError!,
                style: AppTypography.bodySmall.copyWith(color: Colors.white),
              ),
            ),
          Expanded(
            child: Container(
              color: _canvasSurface,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: MotionStateSwitcher(
                      child: _isPreviewMode && _previewBytes != null
                          ? _ProcessedPreviewStage(
                              key: const ValueKey<String>('preview_stage'),
                              bytes: _previewBytes!,
                            )
                          : DocumentCornerCropper(
                              key: const ValueKey<String>('cropper_stage'),
                              imageBytes: _sourceBytes,
                              editParams: _params,
                              onCornersChanged: (corners) => _updateParams(
                                _params.copyWith(corners: corners),
                              ),
                            ),
                    ),
                  ),
                  if (busy)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0x880F172A),
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              color: _panelSurface,
              border: Border(top: BorderSide(color: _panelBorder, width: 1)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_isPreviewMode)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 245),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xs,
                          AppSpacing.lg,
                          AppSpacing.xs,
                        ),
                        child: _EditorControlsPanel(
                          params: _params,
                          busy: busy,
                          onRetakeCamera: () =>
                              _repickFrom(DocumentMediaSource.camera),
                          onRepickGallery: () =>
                              _repickFrom(DocumentMediaSource.gallery),
                          onQuarterTurnsSelected: (turns) => _updateParams(
                            _params.copyWith(quarterTurns: turns),
                          ),
                          onFineAngleChanged: (angle) => _updateParams(
                            _params.copyWith(fineAngleDegrees: angle),
                          ),
                          onBrightnessChanged: (value) => _updateParams(
                            _params.copyWith(brightness: value),
                          ),
                          onContrastChanged: (value) =>
                              _updateParams(_params.copyWith(contrast: value)),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: _ScannerBottomActionBar(
                      isPreviewMode: _isPreviewMode,
                      busy: busy,
                      canProceed: cornerError == null,
                      onCancel: () => Navigator.of(context).pop(),
                      onTogglePreview: _isPreviewMode
                          ? () => setState(() => _isPreviewMode = false)
                          : _enterPreviewMode,
                      onApprove: _approveDocument,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProcessedPreviewStage extends StatelessWidget {
  const _ProcessedPreviewStage({required this.bytes, super.key});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          color: const Color(0xFF1E293B),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.eye, size: 15, color: Colors.white70),
              const SizedBox(width: AppSpacing.xs),
              Text(
                'معاينة النتيجة قبل الاعتماد',
                style: AppTypography.labelMedium.copyWith(
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 4.0,
              child: Center(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EditorControlsPanel extends StatelessWidget {
  const _EditorControlsPanel({
    required this.params,
    required this.busy,
    required this.onRetakeCamera,
    required this.onRepickGallery,
    required this.onQuarterTurnsSelected,
    required this.onFineAngleChanged,
    required this.onBrightnessChanged,
    required this.onContrastChanged,
  });

  final DocumentEditParams params;
  final bool busy;
  final VoidCallback onRetakeCamera;
  final VoidCallback onRepickGallery;
  final ValueChanged<int> onQuarterTurnsSelected;
  final ValueChanged<double> onFineAngleChanged;
  final ValueChanged<double> onBrightnessChanged;
  final ValueChanged<double> onContrastChanged;

  @override
  Widget build(BuildContext context) {
    final currentTurns = params.normalizedQuarterTurns;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _DarkSecondaryAction(
                icon: LucideIcons.camera,
                label: 'إعادة التصوير',
                onPressed: busy ? null : onRetakeCamera,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _DarkSecondaryAction(
                icon: LucideIcons.image,
                label: 'اختيار صورة أخرى',
                onPressed: busy ? null : onRepickGallery,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Text(
              'التدوير',
              style: AppTypography.labelMedium.copyWith(color: Colors.white70),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final entry in const <(int, String)>[
                    (0, '0°'),
                    (1, '90°'),
                    (2, '180°'),
                    (3, '270°'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: currentTurns == entry.$1,
                      onSelected: busy
                          ? null
                          : (_) => onQuarterTurnsSelected(entry.$1),
                      selectedColor: AppColors.primary,
                      backgroundColor: const Color(0xFF0F172A),
                      side: BorderSide(
                        color: currentTurns == entry.$1
                            ? AppColors.primary
                            : const Color(0xFF475569),
                      ),
                      labelStyle: AppTypography.labelMedium.copyWith(
                        color: Colors.white,
                        fontWeight: currentTurns == entry.$1
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          ],
        ),
        _SliderControlRow(
          key: const Key('fine_angle_slider_row'),
          sliderKey: const Key('fine_angle_slider'),
          icon: LucideIcons.rotateCw,
          label: 'زاوية مخصصة',
          valueText: '${params.fineAngleDegrees.round()}°',
          value: params.fineAngleDegrees,
          min: DocumentEditParams.minFineAngleDegrees,
          max: DocumentEditParams.maxFineAngleDegrees,
          onChanged: busy ? null : onFineAngleChanged,
        ),
        _SliderControlRow(
          key: const Key('brightness_slider_row'),
          sliderKey: const Key('brightness_slider'),
          icon: LucideIcons.sun,
          label: 'السطوع',
          valueText: '${(params.brightness * 100).round()}%',
          value: params.brightness,
          min: DocumentEditParams.minBrightness,
          max: DocumentEditParams.maxBrightness,
          onChanged: busy ? null : onBrightnessChanged,
        ),
        _SliderControlRow(
          key: const Key('contrast_slider_row'),
          sliderKey: const Key('contrast_slider'),
          icon: LucideIcons.contrast,
          label: 'التباين',
          valueText: '${(params.contrast * 100).round()}%',
          value: params.contrast,
          min: DocumentEditParams.minContrast,
          max: DocumentEditParams.maxContrast,
          onChanged: busy ? null : onContrastChanged,
        ),
      ],
    );
  }
}

class _DarkSecondaryAction extends StatelessWidget {
  const _DarkSecondaryAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        side: const BorderSide(color: Color(0xFF475569)),
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.labelMedium.copyWith(color: Colors.white),
      ),
    );
  }
}

class _SliderControlRow extends StatelessWidget {
  const _SliderControlRow({
    required this.sliderKey,
    required this.icon,
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    super.key,
  });

  final Key sliderKey;
  final IconData icon;
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white70),
          const SizedBox(width: AppSpacing.xs),
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: AppTypography.labelMedium.copyWith(color: Colors.white70),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppColors.primary,
                inactiveTrackColor: const Color(0xFF475569),
                thumbColor: Colors.white,
                overlayColor: AppColors.primary.withValues(alpha: 0.25),
                trackHeight: 3,
              ),
              child: Slider(
                key: sliderKey,
                value: value.clamp(min, max),
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              valueText,
              textAlign: TextAlign.end,
              style: AppTypography.labelSmall.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerBottomActionBar extends StatelessWidget {
  const _ScannerBottomActionBar({
    required this.isPreviewMode,
    required this.busy,
    required this.canProceed,
    required this.onCancel,
    required this.onTogglePreview,
    required this.onApprove,
  });

  final bool isPreviewMode;
  final bool busy;
  final bool canProceed;
  final VoidCallback onCancel;
  final VoidCallback onTogglePreview;
  final VoidCallback onApprove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        OutlinedButton(
          onPressed: busy ? null : onCancel,
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.transparent,
            foregroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFF475569)),
            minimumSize: const Size(0, AppSpacing.minTouchTarget),
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          ),
          child: const Text('إلغاء'),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: (busy || (!isPreviewMode && !canProceed))
                ? null
                : onTogglePreview,
            style: OutlinedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF475569)),
              minimumSize: const Size(0, AppSpacing.minTouchTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            ),
            icon: Icon(
              isPreviewMode ? LucideIcons.crop : LucideIcons.eye,
              size: 17,
            ),
            label: Text(
              isPreviewMode ? 'تعديل' : 'معاينة',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: (busy || !canProceed) ? null : onApprove,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              minimumSize: const Size(0, AppSpacing.minTouchTarget),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            ),
            icon: const Icon(LucideIcons.check, size: 18),
            label: const Text(
              'اعتماد الصورة',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}
