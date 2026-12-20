import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

/// In-app PDF preview screen allowing users to pinch-zoom, button-zoom, and
/// pan pages before sharing the report file.
///
/// Binds a unique [ValueKey] derived from the title and PDF bytes so changing
/// report dates or filters never shows stale rasterized pages.
class ReportPdfPreviewScreen extends StatefulWidget {
  const ReportPdfPreviewScreen({
    required this.title,
    required this.pdfBytes,
    required this.onShare,
    this.pageRasterizer,
    super.key,
  });

  final String title;
  final Uint8List pdfBytes;
  final Future<void> Function() onShare;

  /// Overrides PDF page rasterization (used by tests, where the native
  /// printing plugin is unavailable). Defaults to [Printing.raster].
  final Future<List<Uint8List>> Function(Uint8List pdfBytes)? pageRasterizer;

  @override
  State<ReportPdfPreviewScreen> createState() => _ReportPdfPreviewScreenState();
}

class _ReportPdfPreviewScreenState extends State<ReportPdfPreviewScreen> {
  static const double _minScale = 0.75;
  static const double _maxScale = 4.0;
  static const double _scaleStep = 0.25;

  final TransformationController _transformationController =
      TransformationController();
  double _currentScale = 1.0;
  bool _isSharing = false;
  List<Uint8List>? _pages;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_onTransformChanged);
    _loadPages();
  }

  /// Rasterizes the PDF once into page images shown inside a single
  /// [InteractiveViewer], so pinch-zoom and drag-pan always reach the top and
  /// bottom of the document (no nested scroll view competing for gestures).
  Future<void> _loadPages() async {
    try {
      final pages = <Uint8List>[];
      final custom = widget.pageRasterizer;
      if (custom != null) {
        pages.addAll(await custom(widget.pdfBytes));
      } else {
        await for (final raster in Printing.raster(widget.pdfBytes, dpi: 120)) {
          pages.add(await raster.toPng());
        }
      }
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _loadFailed = pages.isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pages = const <Uint8List>[];
        _loadFailed = true;
      });
    }
  }

  Widget _buildPagesViewer() {
    final pages = _pages;
    if (pages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadFailed) {
      return const Center(child: Text('تعذر عرض معاينة التقرير.'));
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        return InteractiveViewer(
          key: const Key('pdf_preview_interactive_viewer'),
          transformationController: _transformationController,
          minScale: _minScale,
          maxScale: _maxScale,
          constrained: false,
          boundaryMargin: const EdgeInsets.all(24),
          child: SizedBox(
            width: constraints.maxWidth,
            child: Column(
              children: <Widget>[
                for (final page in pages)
                  Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Image.memory(
                      page,
                      fit: BoxFit.fitWidth,
                      width: double.infinity,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onTransformChanged);
    _transformationController.dispose();
    super.dispose();
  }

  double _readScale(Matrix4 matrix) {
    final s = matrix.storage;
    return math.sqrt(s[0] * s[0] + s[1] * s[1]);
  }

  void _onTransformChanged() {
    final nextScale = _readScale(_transformationController.value)
        .clamp(_minScale, _maxScale);
    if ((nextScale - _currentScale).abs() > 0.01 && mounted) {
      setState(() {
        _currentScale = nextScale;
      });
    }
  }

  void _applyScale(double targetScale, Size viewportSize) {
    final clamped = targetScale.clamp(_minScale, _maxScale);
    if ((clamped - 1.0).abs() < 0.01) {
      _transformationController.value = Matrix4.identity();
      return;
    }

    final current = _readScale(_transformationController.value);
    if (current <= 0) return;

    final focalPoint = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final factor = clamped / current;
    final delta = Matrix4.identity()
      ..translateByDouble(focalPoint.dx, focalPoint.dy, 0, 1)
      ..scaleByDouble(factor, factor, 1, 1)
      ..translateByDouble(-focalPoint.dx, -focalPoint.dy, 0, 1);

    _transformationController.value = delta * _transformationController.value;
  }

  void _zoomIn(Size viewportSize) {
    _applyScale(_currentScale + _scaleStep, viewportSize);
  }

  void _zoomOut(Size viewportSize) {
    _applyScale(_currentScale - _scaleStep, viewportSize);
  }

  void _resetZoom() {
    _transformationController.value = Matrix4.identity();
  }

  Future<void> _handleShare() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await widget.onShare();
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AsyncOperationOverlay(
      isBusy: _isSharing,
      busyLabel: 'جاري مشاركة التقرير...',
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          leading: IconButton(
            tooltip: 'رجوع',
            icon: const Icon(LucideIcons.arrowRight),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'مشاركة PDF',
              icon: const Icon(LucideIcons.share2),
              onPressed: _isSharing ? null : _handleShare,
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final viewportSize = Size(
              constraints.maxWidth,
              constraints.maxHeight,
            );
            return Column(
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.card,
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton(
                        key: const Key('pdf_zoom_out_button'),
                        tooltip: 'تصغير',
                        icon: const Icon(LucideIcons.zoomOut, size: 18),
                        onPressed: _currentScale > _minScale + 0.01
                            ? () => _zoomOut(viewportSize)
                            : null,
                      ),
                      TextButton(
                        key: const Key('pdf_zoom_reset_button'),
                        onPressed: (_currentScale - 1.0).abs() > 0.01
                            ? _resetZoom
                            : null,
                        child: Text(
                          '${(_currentScale * 100).round()}%',
                          style: AppTypography.asTabular(
                            AppTypography.titleSmall,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('pdf_zoom_in_button'),
                        tooltip: 'تكبير',
                        icon: const Icon(LucideIcons.zoomIn, size: 18),
                        onPressed: _currentScale < _maxScale - 0.01
                            ? () => _zoomIn(viewportSize)
                            : null,
                      ),
                    ],
                  ),
                ),
                Expanded(child: _buildPagesViewer()),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: AppSpacing.pagePadding,
                    decoration: const BoxDecoration(
                      color: AppColors.card,
                      border: Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: PrimaryButton(
                      label: 'مشاركة / حفظ PDF',
                      icon: LucideIcons.share2,
                      isFullWidth: true,
                      isLoading: _isSharing,
                      onPressed: _isSharing ? null : _handleShare,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
