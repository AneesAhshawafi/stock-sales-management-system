import 'package:stock_sales_management_system/core/domain/scaled_quantity.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';

import 'ledger_status.dart';
import 'movement_direction.dart';
import 'stock_movement_line.dart';
import 'stock_movement_type.dart';

/// Audit-ready stock movement ledger entry including creator display name,
/// optional attached document, and reversal lineage.
class StockLedgerEntry {
  const StockLedgerEntry({
    required this.id,
    required this.movementType,
    required this.direction,
    required this.occurredAt,
    required this.createdByUserId,
    required this.createdByDisplayName,
    required this.status,
    required this.createdAt,
    required this.lines,
    this.description,
    this.documentNumber,
    this.saleId,
    this.reversedId,
    this.reversedByMovementId,
    this.attachment,
  });

  final int id;
  final StockMovementType movementType;
  final MovementDirection direction;
  final DateTime occurredAt;
  final String? description;
  final String? documentNumber;
  final int? saleId;

  /// For `'correction'` rows: the ID of the original movement that was reversed.
  final int? reversedId;

  /// For `'reversed'` rows: the ID of the compensating `'correction'` movement.
  final int? reversedByMovementId;

  final int createdByUserId;
  final String createdByDisplayName;
  final LedgerStatus status;
  final DateTime createdAt;
  final List<StockMovementLine> lines;
  final DocumentAttachment? attachment;

  /// Sum of line quantities in this movement.
  ScaledQuantity get totalQuantity {
    var total = ScaledQuantity.zero;
    for (final line in lines) {
      total = total + line.quantity;
    }
    return total;
  }

  /// First line item for single-product movements (opening, receipt, issue).
  StockMovementLine? get primaryLine => lines.isEmpty ? null : lines.first;

  /// Whether this movement has already been reversed.
  bool get isReversed => status == LedgerStatus.reversed;

  /// Whether this entry can be manually reversed from the Stock Ledger UI.
  ///
  /// Sales movements are reversed through invoice reversal so stock, sale, and
  /// cashbox stay synchronized; zero-quantity openings and corrections cannot
  /// be reversed.
  bool get canBeReversed =>
      status == LedgerStatus.posted &&
      movementType != StockMovementType.correction &&
      movementType != StockMovementType.sale &&
      totalQuantity.isPositive;

  StockLedgerEntry copyWith({
    int? id,
    StockMovementType? movementType,
    MovementDirection? direction,
    DateTime? occurredAt,
    String? description,
    bool clearDescription = false,
    String? documentNumber,
    bool clearDocumentNumber = false,
    int? saleId,
    bool clearSaleId = false,
    int? reversedId,
    bool clearReversedId = false,
    int? reversedByMovementId,
    bool clearReversedByMovementId = false,
    int? createdByUserId,
    String? createdByDisplayName,
    LedgerStatus? status,
    DateTime? createdAt,
    List<StockMovementLine>? lines,
    DocumentAttachment? attachment,
    bool clearAttachment = false,
  }) {
    return StockLedgerEntry(
      id: id ?? this.id,
      movementType: movementType ?? this.movementType,
      direction: direction ?? this.direction,
      occurredAt: occurredAt ?? this.occurredAt,
      description: clearDescription ? null : (description ?? this.description),
      documentNumber: clearDocumentNumber
          ? null
          : (documentNumber ?? this.documentNumber),
      saleId: clearSaleId ? null : (saleId ?? this.saleId),
      reversedId: clearReversedId ? null : (reversedId ?? this.reversedId),
      reversedByMovementId: clearReversedByMovementId
          ? null
          : (reversedByMovementId ?? this.reversedByMovementId),
      createdByUserId: createdByUserId ?? this.createdByUserId,
      createdByDisplayName: createdByDisplayName ?? this.createdByDisplayName,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      lines: lines ?? this.lines,
      attachment: clearAttachment ? null : (attachment ?? this.attachment),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StockLedgerEntry &&
            other.id == id &&
            other.movementType == movementType &&
            other.direction == direction &&
            other.occurredAt == occurredAt &&
            other.description == description &&
            other.documentNumber == documentNumber &&
            other.saleId == saleId &&
            other.reversedId == reversedId &&
            other.reversedByMovementId == reversedByMovementId &&
            other.createdByUserId == createdByUserId &&
            other.createdByDisplayName == createdByDisplayName &&
            other.status == status &&
            other.createdAt == createdAt &&
            _listEquals(other.lines, lines) &&
            other.attachment == attachment);
  }

  @override
  int get hashCode => Object.hash(
    id,
    movementType,
    direction,
    occurredAt,
    description,
    documentNumber,
    saleId,
    reversedId,
    reversedByMovementId,
    createdByUserId,
    createdByDisplayName,
    status,
    createdAt,
    Object.hashAll(lines),
    attachment,
  );

  @override
  String toString() {
    return 'StockLedgerEntry(id: $id, movementType: $movementType, '
        'direction: $direction, occurredAt: $occurredAt, '
        'createdByDisplayName: $createdByDisplayName, status: $status, '
        'lines: ${lines.length}, hasAttachment: ${attachment != null})';
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
