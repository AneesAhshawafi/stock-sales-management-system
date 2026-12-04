import 'package:stock_sales_management_system/core/domain/money.dart';

import 'sale_line.dart';
import 'sale_status.dart';

/// Sales invoice header (`sales` table) with optional embedded [lines].
class Sale {
  const Sale({
    required this.id,
    required this.occurredAt,
    required this.createdByUserId,
    required this.status,
    required this.total,
    required this.createdAt,
    this.invoiceNumber,
    this.lines = const <SaleLine>[],
  });

  final int id;
  final String? invoiceNumber;
  final DateTime occurredAt;
  final int createdByUserId;
  final SaleStatus status;
  final Money total;
  final DateTime createdAt;
  final List<SaleLine> lines;

  bool get isPosted => status == SaleStatus.posted;
  bool get isReversed => status == SaleStatus.reversed;

  Sale copyWith({
    int? id,
    String? invoiceNumber,
    DateTime? occurredAt,
    int? createdByUserId,
    SaleStatus? status,
    Money? total,
    DateTime? createdAt,
    List<SaleLine>? lines,
  }) {
    return Sale(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      occurredAt: occurredAt ?? this.occurredAt,
      createdByUserId: createdByUserId ?? this.createdByUserId,
      status: status ?? this.status,
      total: total ?? this.total,
      createdAt: createdAt ?? this.createdAt,
      lines: lines ?? this.lines,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Sale &&
            other.id == id &&
            other.invoiceNumber == invoiceNumber &&
            other.occurredAt == occurredAt &&
            other.createdByUserId == createdByUserId &&
            other.status == status &&
            other.total == total &&
            other.createdAt == createdAt &&
            _listEquals(other.lines, lines));
  }

  @override
  int get hashCode => Object.hash(
    id,
    invoiceNumber,
    occurredAt,
    createdByUserId,
    status,
    total,
    createdAt,
    Object.hashAll(lines),
  );

  @override
  String toString() =>
      'Sale(id: $id, invoiceNumber: $invoiceNumber, status: $status, '
      'total: $total)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
