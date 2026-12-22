import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:stock_sales_management_system/core/data/app_paths.dart';
import 'package:stock_sales_management_system/core/domain/iso_date.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/movement_direction.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_product_balance.dart';
import '../../domain/entities/report_product_type_filter.dart';
import '../../domain/entities/report_type.dart';

typedef FontAssetLoader = Future<ByteData> Function(String assetPath);
typedef ReportAttachmentLoader = Future<Uint8List?> Function(String path);

/// Generates print-ready RTL Arabic PDF documents using `package:pdf` and the
/// bundled offline `Cairo` font family.
class PdfReportGenerator {
  PdfReportGenerator({
    this._appPaths,
    FontAssetLoader? fontLoader,
    this._attachmentLoader,
  }) : _fontLoader = fontLoader ?? rootBundle.load;

  static const String _regularFontAsset = 'assets/fonts/Cairo-Regular.ttf';
  static const String _boldFontAsset = 'assets/fonts/Cairo-Bold.ttf';

  static final PdfColor _borderColor = PdfColor.fromInt(0xFFE2E8F0);
  static final PdfColor _textPrimary = PdfColor.fromInt(0xFF1E293B);
  static final PdfColor _textSecondary = PdfColor.fromInt(0xFF64748B);
  static final PdfColor _primaryColor = PdfColor.fromInt(0xFF2563EB);
  static final PdfColor _incomingColor = PdfColor.fromInt(0xFF0F766E);
  static final PdfColor _outgoingColor = PdfColor.fromInt(0xFFDC2626);

  final AppPaths? _appPaths;
  final FontAssetLoader _fontLoader;
  final ReportAttachmentLoader? _attachmentLoader;

  /// Creates a `Cairo` [pw.TtfFont] with `U+FEF1` (isolated Arabic Yeh in
  /// `ر.ي` / `شاي`) mapped to Cairo's native `U+064A` glyph.
  static pw.TtfFont createPatchedCairoFont(ByteData data) =>
      _CairoArabicTtfFont(data);

  Future<pw.ThemeData> _loadTheme() async {
    final regularData = await _fontLoader(_regularFontAsset);
    final boldData = await _fontLoader(_boldFontAsset);
    return pw.ThemeData.withFont(
      base: createPatchedCairoFont(regularData),
      bold: createPatchedCairoFont(boldData),
    );
  }

  Future<Uint8List?> _loadAttachmentBytes(String? relativePath) async {
    if (relativePath == null || relativePath.trim().isEmpty) {
      return null;
    }
    if (_attachmentLoader != null) {
      return _attachmentLoader(relativePath);
    }
    final appPaths = _appPaths;
    if (appPaths == null) {
      return null;
    }
    try {
      final absPath = appPaths.resolveRelativeDocumentPath(relativePath);
      final file = File(absPath);
      if (!await file.exists()) {
        return null;
      }
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  static const int _maxAttachmentSidePx = 1200;

  /// Normalizes every attachment photo off the UI isolate before embedding it
  /// in the PDF: decodes, fixes EXIF orientation, caps the longest dimension at
  /// [_maxAttachmentSidePx] (preserving aspect ratio), and re-encodes as
  /// baseline JPEG. Returns `null` when decoding/encoding fails so a single
  /// bad image never crashes the whole report.
  static Future<Uint8List?> _normalizeAttachmentForPdf(Uint8List bytes) async {
    try {
      return await Isolate.run(() {
        final decoded = img.decodeImage(bytes);
        if (decoded == null) return null;
        final oriented = img.bakeOrientation(decoded);
        final img.Image resized;
        if (oriented.width > _maxAttachmentSidePx ||
            oriented.height > _maxAttachmentSidePx) {
          if (oriented.width >= oriented.height) {
            resized = img.copyResize(
              oriented,
              width: _maxAttachmentSidePx,
              interpolation: img.Interpolation.average,
            );
          } else {
            resized = img.copyResize(
              oriented,
              height: _maxAttachmentSidePx,
              interpolation: img.Interpolation.average,
            );
          }
        } else {
          resized = oriented;
        }
        return Uint8List.fromList(img.encodeJpg(resized, quality: 78));
      });
    } catch (_) {
      return null;
    }
  }

  Future<pw.MemoryImage?> _tryDecodeImage(Uint8List bytes) async {
    try {
      final normalized = await _normalizeAttachmentForPdf(bytes);
      if (normalized == null || normalized.isEmpty) {
        return null;
      }
      return pw.MemoryImage(normalized);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List> generateFinancialReportPdf(
    DailyFinancialReport report,
  ) async {
    final theme = await _loadTheme();
    final pdf = pw.Document(theme: theme);

    final attachments = <_PdfAttachmentItem>[];
    for (var i = 0; i < report.entries.length; i++) {
      final entry = report.entries[i];
      final paths = entry.effectiveAttachmentPaths;
      for (var j = 0; j < paths.length; j++) {
        final bytes = await _loadAttachmentBytes(paths[j]);
        if (bytes != null && bytes.isNotEmpty) {
          final image = await _tryDecodeImage(bytes);
          if (image != null) {
            final suffix = paths.length > 1 ? ' (${j + 1})' : '';
            attachments.add(
              _PdfAttachmentItem(
                referenceLabel:
                    'عملية #${i + 1}$suffix - ${entry.transactionType.arabicLabel} (${IsoDate.formatTimeHm(entry.occurredAt)})',
                description: entry.description,
                image: image,
              ),
            );
          }
        }
      }
    }

    final subtitleParts = <String>['العملة: ر.ي'];
    if (report.isProductFiltered) {
      subtitleParts.add(
        'مفلتر حسب المنتجات (${report.filteredProductIds.length})',
      );
    } else if (report.productTypeFilter != ReportProductTypeFilter.all) {
      subtitleParts.add(
        'نطاق المنتجات: ${report.productTypeFilter.arabicLabel}',
      );
    }
    if (report.warehouseName != null) {
      subtitleParts.add('مخزن الباقي: ${report.warehouseName}');
    }

    pdf.addPage(
      pw.MultiPage(
        maxPages: 100,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          textDirection: pw.TextDirection.rtl,
          theme: theme,
        ),
        build: (context) => <pw.Widget>[
          _buildHeader(
            title: ReportType.dailyFinancial.arabicTitle,
            date: report.periodLabel,
            subtitle: subtitleParts.join(' • '),
          ),
          pw.SizedBox(height: 12),
          _buildFinancialSummaryRow(report),
          if (report.endingProductBalances.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 14),
            ..._buildEndingStockBalancesSection(
              report.endingProductBalances,
              endDate: report.effectiveEndDate,
              warehouseName: report.warehouseName,
            ),
          ],
          pw.SizedBox(height: 14),
          if (report.entries.isEmpty)
            _buildEmptyBox('لا توجد عمليات مالية مسجلة لهذه الفترة.')
          else
            _buildFinancialTable(report),
          if (attachments.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 18),
            ..._buildAttachmentsAppendix(attachments),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  Future<Uint8List> generateInventoryReportPdf(
    DailyInventoryReport report,
  ) async {
    final theme = await _loadTheme();
    final pdf = pw.Document(theme: theme);

    final attachments = <_PdfAttachmentItem>[];
    for (var i = 0; i < report.entries.length; i++) {
      final entry = report.entries[i];
      final paths = entry.effectiveAttachmentPaths;
      for (var j = 0; j < paths.length; j++) {
        final bytes = await _loadAttachmentBytes(paths[j]);
        if (bytes != null && bytes.isNotEmpty) {
          final image = await _tryDecodeImage(bytes);
          if (image != null) {
            final suffix = paths.length > 1 ? ' (${j + 1})' : '';
            attachments.add(
              _PdfAttachmentItem(
                referenceLabel:
                    'حركة #${i + 1}$suffix - ${entry.productName} (${entry.sourceLabel})',
                description: entry.description,
                image: image,
              ),
            );
          }
        }
      }
    }

    final subtitleParts = <String>[
      'ملخص حركات المخزون والمبيعات المجمعة',
      if (report.warehouseName != null) 'المخزن: ${report.warehouseName}',
      if (report.isProductFiltered)
        'مفلتر حسب المنتجات (${report.filteredProductIds.length})'
      else if (report.productTypeFilter != ReportProductTypeFilter.all)
        'نطاق المنتجات: ${report.productTypeFilter.arabicLabel}',
    ];

    pdf.addPage(
      pw.MultiPage(
        maxPages: 100,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          textDirection: pw.TextDirection.rtl,
          theme: theme,
        ),
        build: (context) => <pw.Widget>[
          _buildHeader(
            title: ReportType.dailyInventory.arabicTitle,
            date: report.periodLabel,
            subtitle: subtitleParts.join(' • '),
          ),
          if (report.endingProductBalances.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 14),
            ..._buildEndingStockBalancesSection(
              report.endingProductBalances,
              endDate: report.effectiveEndDate,
              warehouseName: report.warehouseName,
            ),
          ],
          pw.SizedBox(height: 14),
          if (report.entries.isEmpty)
            _buildEmptyBox('لا توجد حركات مخزون مسجلة لهذه الفترة.')
          else
            _buildInventoryTable(report),
          if (attachments.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 18),
            ..._buildAttachmentsAppendix(attachments),
          ],
        ],
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildHeader({
    required String title,
    required String date,
    required String subtitle,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _borderColor, width: 1),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: _textPrimary,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  subtitle,
                  style: pw.TextStyle(fontSize: 10, color: _textSecondary),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Text(
            'الفترة: $date',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFinancialSummaryRow(DailyFinancialReport report) {
    if (report.isProductFiltered) {
      return pw.Row(
        children: <pw.Widget>[
          pw.Expanded(
            child: _buildSummaryCell(
              'إجمالي مبيعات المنتجات المحددة',
              report.totalIncoming.format(),
              valueColor: _primaryColor,
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: _buildSummaryCell(
              'عدد الفواتير المطابقة',
              '${report.entries.length}',
            ),
          ),
        ],
      );
    }

    return pw.Row(
      children: <pw.Widget>[
        pw.Expanded(
          child: _buildSummaryCell(
            report.isSingleDay ? 'رصيد بداية اليوم' : 'رصيد بداية الفترة',
            report.openingDayBalance.format(),
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _buildSummaryCell(
            'إجمالي الداخل',
            report.totalIncoming.format(),
            valueColor: _incomingColor,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _buildSummaryCell(
            'إجمالي الخارج',
            report.totalOutgoing.format(),
            valueColor: _outgoingColor,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _buildSummaryCell(
            'الرصيد النهائي',
            report.closingBalance.format(),
            valueColor: _primaryColor,
          ),
        ),
      ],
    );
  }

  pw.Widget _buildSummaryCell(
    String label,
    String value, {
    PdfColor? valueColor,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _borderColor, width: 1),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            label,
            style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: valueColor ?? _textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFinancialTable(DailyFinancialReport report) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _borderColor, width: 1),
          ),
        ),
        children: <pw.Widget>[
          _headerCell('الوصف'),
          _headerCell('النوع'),
          _headerCell('المبلغ'),
        ],
      ),
    ];

    for (final entry in report.entries) {
      final isIncoming = entry.direction == CashDirection.inDirection;
      final typeLabel = entry.transactionType == CashTransactionType.sale
          ? 'مبيعات (${entry.operatorName})'
          : entry.transactionType.arabicLabel;
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _borderColor, width: 0.5),
            ),
          ),
          children: <pw.Widget>[
            _dataCell(entry.description),
            _dataCell(typeLabel),
            _dataCell(
              '${isIncoming ? '+' : '-'}${entry.amount.format()}',
              color: isIncoming ? _incomingColor : _outgoingColor,
              bold: true,
            ),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _borderColor, width: 0.75),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(2.7),
        1: pw.FlexColumnWidth(1.8),
        2: pw.FlexColumnWidth(1.5),
      },
      children: rows,
    );
  }

  pw.Widget _buildInventoryTable(DailyInventoryReport report) {
    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _borderColor, width: 1),
          ),
        ),
        children: <pw.Widget>[
          _headerCell('الوصف'),
          _headerCell('الاتجاه'),
          _headerCell('الوحدة'),
          _headerCell('الكمية'),
          _headerCell('المنتج'),
          _headerCell('رقم الحركة'),
        ],
      ),
    ];

    for (final entry in report.entries) {
      final isIncoming = entry.direction == MovementDirection.inDirection;
      final movementNumber = entry.movementId != null
          ? '#${entry.movementId}'
          : 'مجمع';
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _borderColor, width: 0.5),
            ),
          ),
          children: <pw.Widget>[
            _dataCell(entry.description),
            _dataCell(
              entry.direction.arabicLabel,
              color: isIncoming ? _incomingColor : _outgoingColor,
            ),
            _dataCell(entry.unitName),
            _dataCell(
              '${isIncoming ? '+' : '-'}${entry.quantity.toDisplayString()}',
              color: isIncoming ? _incomingColor : _outgoingColor,
              bold: true,
            ),
            _dataCell(entry.productName, bold: true),
            _dataCell(movementNumber),
          ],
        ),
      );
    }

    return pw.Table(
      border: pw.TableBorder.all(color: _borderColor, width: 0.75),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(2.3),
        1: pw.FlexColumnWidth(1.1),
        2: pw.FlexColumnWidth(1.0),
        3: pw.FlexColumnWidth(1.2),
        4: pw.FlexColumnWidth(1.9),
        5: pw.FlexColumnWidth(1.1),
      },
      children: rows,
    );
  }

  /// Renders remaining stock statistics per product as clear color-coded cards
  /// (red when out of stock, amber when low, teal when available).
  List<pw.Widget> _buildEndingStockBalancesSection(
    List<ReportProductBalance> balances, {
    required String endDate,
    String? warehouseName,
  }) {
    final warehouseSuffix = warehouseName != null ? ' • $warehouseName' : '';
    const cardSpacing = 8.0;
    const cardWidth = 166.0;

    return <pw.Widget>[
      pw.Text(
        'الكميات المتبقية حتى $endDate$warehouseSuffix',
        style: pw.TextStyle(
          fontSize: 11.5,
          fontWeight: pw.FontWeight.bold,
          color: _textPrimary,
        ),
      ),
      pw.SizedBox(height: 8),
      pw.Wrap(
        spacing: cardSpacing,
        runSpacing: cardSpacing,
        children: <pw.Widget>[
          for (final item in balances) _buildEndingBalanceCard(item, cardWidth),
        ],
      ),
    ];
  }

  pw.Widget _buildEndingBalanceCard(ReportProductBalance item, double width) {
    final scaled = item.remainingBalance.scaledValue;
    final isEmpty = scaled <= 0;
    final isLow = !isEmpty && scaled <= 5000;

    final PdfColor bg;
    final PdfColor border;
    final PdfColor accent;
    final String statusLabel;

    if (isEmpty) {
      bg = PdfColor.fromInt(0xFFFEF2F2);
      border = PdfColor.fromInt(0xFFFCA5A5);
      accent = _outgoingColor;
      statusLabel = 'نفد المخزون';
    } else if (isLow) {
      bg = PdfColor.fromInt(0xFFFFFBEB);
      border = PdfColor.fromInt(0xFFFCD34D);
      accent = PdfColor.fromInt(0xFFD97706);
      statusLabel = 'رصيد منخفض';
    } else {
      bg = PdfColor.fromInt(0xFFF0FDFA);
      border = PdfColor.fromInt(0xFF5EEAD4);
      accent = _incomingColor;
      statusLabel = 'متوفر';
    }

    return pw.Container(
      width: width,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: bg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: border, width: 0.9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: <pw.Widget>[
          pw.Text(
            statusLabel,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            item.productName,
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: _textPrimary,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            '${item.remainingBalance.toDisplayString()} ${item.unitName}',
            style: pw.TextStyle(
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }

  List<pw.Widget> _buildAttachmentsAppendix(List<_PdfAttachmentItem> items) {
    return <pw.Widget>[
      pw.Text(
        'ملحق صور المستندات المرفقة',
        style: pw.TextStyle(
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
          color: _textPrimary,
        ),
      ),
      pw.SizedBox(height: 8),
      for (final item in items)
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 12),
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border.all(color: _borderColor, width: 0.75),
            borderRadius: pw.BorderRadius.circular(6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: <pw.Widget>[
              pw.Text(
                item.referenceLabel,
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _textPrimary,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                item.description,
                style: pw.TextStyle(fontSize: 8.5, color: _textSecondary),
              ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.ConstrainedBox(
                  constraints: const pw.BoxConstraints(
                    maxWidth: 460,
                    maxHeight: 240,
                  ),
                  child: pw.Image(item.image, fit: pw.BoxFit.contain),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  pw.Widget _buildEmptyBox(String message) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _borderColor, width: 1),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Center(
        child: pw.Text(
          message,
          style: pw.TextStyle(fontSize: 10, color: _textSecondary),
        ),
      ),
    );
  }

  pw.Widget _headerCell(String text) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: _textPrimary,
        ),
      ),
    );
  }

  pw.Widget _dataCell(String text, {PdfColor? color, bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? _textPrimary,
        ),
      ),
    );
  }
}

class _PdfAttachmentItem {
  const _PdfAttachmentItem({
    required this.referenceLabel,
    required this.description,
    required this.image,
  });

  final String referenceLabel;
  final String description;
  final pw.MemoryImage image;
}

/// [pw.TtfFont] wrapper for `Cairo` that maps the legacy Arabic Presentation
/// Form-B isolated Yeh codepoint (`U+FEF1`, emitted by `package:pdf`'s bidi
/// shaper for words like `ر.ي` and `شاي`) to `Cairo`'s native isolated Yeh
/// glyph (`U+064A`), preventing missing/garbled currency symbols in PDFs.
class _CairoArabicTtfFont extends pw.TtfFont {
  _CairoArabicTtfFont(super.data);

  @override
  PdfFont buildFont(PdfDocument pdfDocument) {
    final pdfFont = super.buildFont(pdfDocument) as PdfTtfFont;
    final yehGlyph = pdfFont.font.charToGlyphIndexMap[0x064A];
    if (yehGlyph != null &&
        !pdfFont.font.charToGlyphIndexMap.containsKey(0xFEF1)) {
      pdfFont.font.charToGlyphIndexMap[0xFEF1] = yehGlyph;
    }
    return pdfFont;
  }
}
