import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';

/// Single document image entry rendered inside [DocumentPreviewDialog].
class DocumentPreviewItem {
  const DocumentPreviewItem({
    required this.bytes,
    required this.title,
    this.subtitle,
  });

  final Uint8List bytes;
  final String title;
  final String? subtitle;
}

/// Full-screen / modal preview dialog for inspecting one or more attached or
/// pending scanned documents with pan, zoom, and swipeable gallery navigation.
class DocumentPreviewDialog extends StatefulWidget {
  DocumentPreviewDialog({
    required Uint8List bytes,
    required String title,
    super.key,
    String? subtitle,
  }) : items = <DocumentPreviewItem>[
         DocumentPreviewItem(bytes: bytes, title: title, subtitle: subtitle),
       ],
       initialIndex = 0;

  const DocumentPreviewDialog.gallery({
    required this.items,
    super.key,
    this.initialIndex = 0,
  });

  final List<DocumentPreviewItem> items;
  final int initialIndex;

  static Future<void> show(
    BuildContext context, {
    required Uint8List bytes,
    required String title,
    String? subtitle,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) =>
          DocumentPreviewDialog(bytes: bytes, title: title, subtitle: subtitle),
    );
  }

  static Future<void> showGallery(
    BuildContext context, {
    required List<DocumentPreviewItem> items,
    int initialIndex = 0,
  }) {
    if (items.isEmpty) {
      return Future<void>.value();
    }
    final safeIndex = initialIndex.clamp(0, items.length - 1);
    return showDialog<void>(
      context: context,
      builder: (_) =>
          DocumentPreviewDialog.gallery(items: items, initialIndex: safeIndex),
    );
  }

  @override
  State<DocumentPreviewDialog> createState() => _DocumentPreviewDialogState();
}

class _DocumentPreviewDialogState extends State<DocumentPreviewDialog> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.items.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int index) {
    if (index < 0 || index >= widget.items.length) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.items[_currentIndex];
    final hasMultiple = widget.items.length > 1;

    return Dialog(
      backgroundColor: AppColors.textPrimary,
      insetPadding: const EdgeInsets.all(AppSpacing.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.cardRadiusLarge),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          current.title,
                          style: AppTypography.titleMedium.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (current.subtitle != null &&
                            current.subtitle!.trim().isNotEmpty)
                          Text(
                            current.subtitle!,
                            style: AppTypography.bodySmall.copyWith(
                              color: Colors.white70,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  if (hasMultiple) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF334155),
                        borderRadius: BorderRadius.circular(AppSpacing.sm),
                      ),
                      child: Text(
                        '${_currentIndex + 1} / ${widget.items.length}',
                        style: AppTypography.bodySmall.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFF334155)),
            Expanded(
              child: Container(
                color: const Color(0xFF0F172A),
                padding: const EdgeInsets.all(AppSpacing.md),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: widget.items.length,
                  onPageChanged: (index) =>
                      setState(() => _currentIndex = index),
                  itemBuilder: (_, index) {
                    final item = widget.items[index];
                    return InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Center(
                        child: Image.memory(
                          item.bytes,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            if (hasMultiple) ...[
              const Divider(height: 1, color: Color(0xFF334155)),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _currentIndex > 0
                          ? () => _goToPage(_currentIndex - 1)
                          : null,
                      icon: const Icon(LucideIcons.chevronRight),
                      label: const Text('السابق'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white38,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _currentIndex < widget.items.length - 1
                          ? () => _goToPage(_currentIndex + 1)
                          : null,
                      icon: const Icon(LucideIcons.chevronLeft),
                      label: const Text('التالي'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        disabledForegroundColor: Colors.white38,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
