import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';

import 'sale.dart';
import 'sale_line.dart';

/// Full invoice details view model combining [sale], enriched [lines]
/// (including product/unit names), [warehouseName], [createdByDisplayName], and
/// attached documents ([attachments] / legacy [attachment]).
class SaleDetails {
  const SaleDetails({
    required this.sale,
    required this.lines,
    required this.createdByDisplayName,
    this.warehouseName = 'المخزن الرئيسي',
    this.attachment,
    this.attachments = const <DocumentAttachment>[],
  });

  final Sale sale;
  final List<SaleLine> lines;
  final String createdByDisplayName;
  final String warehouseName;
  final DocumentAttachment? attachment;
  final List<DocumentAttachment> attachments;

  List<DocumentAttachment> get effectiveAttachments {
    if (attachments.isNotEmpty) {
      return attachments;
    }
    if (attachment != null) {
      return <DocumentAttachment>[attachment!];
    }
    return const <DocumentAttachment>[];
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleDetails &&
            other.sale == sale &&
            _listEquals(other.lines, lines) &&
            other.createdByDisplayName == createdByDisplayName &&
            other.warehouseName == warehouseName &&
            other.attachment == attachment &&
            _listEquals(other.attachments, attachments));
  }

  @override
  int get hashCode => Object.hash(
    sale,
    Object.hashAll(lines),
    createdByDisplayName,
    warehouseName,
    attachment,
    Object.hashAll(attachments),
  );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
