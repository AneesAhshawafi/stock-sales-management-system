import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:printing/printing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';

/// In-app PDF preview screen allowing users to inspect pages and zoom before
/// sharing the report file.
class ReportPdfPreviewScreen extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          tooltip: 'رجوع',
          icon: const Icon(LucideIcons.arrowRight),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'مشاركة PDF',
            icon: const Icon(LucideIcons.share2),
            onPressed: () async {
              await onShare();
            },
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: PdfPreview(
              build: (_) async => pdfBytes,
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
                onPressed: () async {
                  await onShare();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
