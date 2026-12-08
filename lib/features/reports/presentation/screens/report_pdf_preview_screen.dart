import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

/// In-app PDF preview screen allowing users to inspect pages and zoom before
/// sharing the report file.
///
/// Binds a unique [ValueKey] derived from the title and PDF bytes so changing
/// report dates or filters never shows stale rasterized pages.
class ReportPdfPreviewScreen extends StatefulWidget {
  const ReportPdfPreviewScreen({
    required this.title,
    required this.pdfBytes,
    required this.onShare,
    super.key,
  });

  final String title;
  final Uint8List pdfBytes;
  final Future<void> Function() onShare;

  @override
  State<ReportPdfPreviewScreen> createState() => _ReportPdfPreviewScreenState();
}

class _ReportPdfPreviewScreenState extends State<ReportPdfPreviewScreen> {
  bool _isSharing = false;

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
    final previewSignature =
        '${widget.title}_${widget.pdfBytes.length}_'
        '${Object.hashAll(widget.pdfBytes.take(64))}_'
        '${Object.hashAll(widget.pdfBytes.reversed.take(64))}';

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
        body: Column(
          children: <Widget>[
            Expanded(
              child: PdfPreview(
                key: ValueKey<String>(previewSignature),
                pdfFileName: '${widget.title}.pdf',
                build: (_) async => widget.pdfBytes,
                useActions: false,
                canChangeOrientation: false,
                canChangePageFormat: false,
                canDebug: false,
                pdfPreviewPageDecoration: BoxDecoration(
                  color: AppColors.card,
                  border: Border.all(color: AppColors.border),
                ),
                loadingWidget: const Center(child: CircularProgressIndicator()),
              ),
            ),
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
        ),
      ),
    );
  }
}
