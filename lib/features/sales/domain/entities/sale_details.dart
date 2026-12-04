import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';

import 'sale.dart';
import 'sale_line.dart';

/// Full invoice details view model combining [sale], enriched [lines]
/// (including product/unit names), [createdByDisplayName], and optional
/// [attachment].
class SaleDetails {
  const SaleDetails({
    required this.sale,
    required this.lines,
    required this.createdByDisplayName,
    this.attachment,
  });

  final Sale sale;
  final List<SaleLine> lines;
  final String createdByDisplayName;
  final DocumentAttachment? attachment;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleDetails &&
            other.sale == sale &&
            _listEquals(other.lines, lines) &&
            other.createdByDisplayName == createdByDisplayName &&
            other.attachment == attachment);
  }

  @override
  int get hashCode => Object.hash(
    sale,
    Object.hashAll(lines),
    createdByDisplayName,
    attachment,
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
