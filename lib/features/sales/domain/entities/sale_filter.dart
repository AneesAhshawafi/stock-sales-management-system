import 'sale_status.dart';

/// Query filter for listing sales invoices.
class SaleFilter {
  const SaleFilter({
    this.searchQuery,
    this.date,
    this.fromDate,
    this.toDate,
    this.status,
    this.warehouseId,
  });

  /// Optional search string matched against `invoice_number`.
  final String? searchQuery;

  /// Optional single local calendar day filter.
  final DateTime? date;

  /// Optional inclusive start local calendar day.
  final DateTime? fromDate;

  /// Optional inclusive end local calendar day.
  final DateTime? toDate;

  /// Optional invoice status filter.
  final SaleStatus? status;

  /// Optional warehouse filter.
  final int? warehouseId;

  SaleFilter copyWith({
    String? searchQuery,
    bool clearSearchQuery = false,
    DateTime? date,
    bool clearDate = false,
    DateTime? fromDate,
    bool clearFromDate = false,
    DateTime? toDate,
    bool clearToDate = false,
    SaleStatus? status,
    bool clearStatus = false,
    int? warehouseId,
    bool clearWarehouseId = false,
  }) {
    return SaleFilter(
      searchQuery: clearSearchQuery ? null : (searchQuery ?? this.searchQuery),
      date: clearDate ? null : (date ?? this.date),
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
      status: clearStatus ? null : (status ?? this.status),
      warehouseId: clearWarehouseId ? null : (warehouseId ?? this.warehouseId),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SaleFilter &&
            other.searchQuery == searchQuery &&
            other.date == date &&
            other.fromDate == fromDate &&
            other.toDate == toDate &&
            other.status == status &&
            other.warehouseId == warehouseId);
  }

  @override
  int get hashCode =>
      Object.hash(searchQuery, date, fromDate, toDate, status, warehouseId);
}
