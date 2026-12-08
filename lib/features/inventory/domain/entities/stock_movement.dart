import 'ledger_status.dart';
import 'movement_direction.dart';
import 'stock_movement_line.dart';
import 'stock_movement_type.dart';

/// Stock movement header and its product lines (`stock_movements`).
class StockMovement {
  const StockMovement({
    required this.id,
    required this.movementType,
    required this.direction,
    required this.occurredAt,
    required this.createdByUserId,
    required this.status,
    required this.createdAt,
    this.warehouseId = 1,
    this.targetWarehouseId,
    this.description,
    this.documentNumber,
    this.saleId,
    this.reversedId,
    this.lines = const <StockMovementLine>[],
  });

  final int id;
  final StockMovementType movementType;
  final MovementDirection direction;
  final DateTime occurredAt;
  final String? description;
  final String? documentNumber;
  final int? saleId;
  final int? reversedId;
  final int warehouseId;
  final int? targetWarehouseId;
  final int createdByUserId;
  final LedgerStatus status;
  final DateTime createdAt;
  final List<StockMovementLine> lines;

  StockMovement copyWith({
    int? id,
    StockMovementType? movementType,
    MovementDirection? direction,
    DateTime? occurredAt,
    int? warehouseId,
    int? targetWarehouseId,
    bool clearTargetWarehouseId = false,
    String? description,
    bool clearDescription = false,
    String? documentNumber,
    bool clearDocumentNumber = false,
    int? saleId,
    bool clearSaleId = false,
    int? reversedId,
    bool clearReversedId = false,
    int? createdByUserId,
    LedgerStatus? status,
    DateTime? createdAt,
    List<StockMovementLine>? lines,
  }) {
    return StockMovement(
      id: id ?? this.id,
      movementType: movementType ?? this.movementType,
      direction: direction ?? this.direction,
      occurredAt: occurredAt ?? this.occurredAt,
      warehouseId: warehouseId ?? this.warehouseId,
      targetWarehouseId: clearTargetWarehouseId
          ? null
          : (targetWarehouseId ?? this.targetWarehouseId),
      description: clearDescription ? null : (description ?? this.description),
      documentNumber: clearDocumentNumber
          ? null
          : (documentNumber ?? this.documentNumber),
      saleId: clearSaleId ? null : (saleId ?? this.saleId),
      reversedId: clearReversedId ? null : (reversedId ?? this.reversedId),
      createdByUserId: createdByUserId ?? this.createdByUserId,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      lines: lines ?? this.lines,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StockMovement &&
            other.id == id &&
            other.movementType == movementType &&
            other.direction == direction &&
            other.occurredAt == occurredAt &&
            other.description == description &&
            other.documentNumber == documentNumber &&
            other.saleId == saleId &&
            other.reversedId == reversedId &&
            other.warehouseId == warehouseId &&
            other.targetWarehouseId == targetWarehouseId &&
            other.createdByUserId == createdByUserId &&
            other.status == status &&
            other.createdAt == createdAt &&
            _listEquals(other.lines, lines));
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
    warehouseId,
    targetWarehouseId,
    createdByUserId,
    status,
    createdAt,
    Object.hashAll(lines),
  );

  @override
  String toString() {
    return 'StockMovement(id: $id, movementType: $movementType, '
        'direction: $direction, occurredAt: $occurredAt, '
        'warehouseId: $warehouseId, targetWarehouseId: $targetWarehouseId, '
        'saleId: $saleId, reversedId: $reversedId, status: $status, '
        'lines: ${lines.length})';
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
