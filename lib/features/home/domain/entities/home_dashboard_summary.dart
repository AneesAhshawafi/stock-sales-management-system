import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/features/inventory/domain/entities/product_stock_summary.dart';

/// Read-only dashboard summary displayed on [HomeScreen].
///
/// Intentionally excludes profit or COGS metrics per `docs/ui_ux_specification.md`
/// §2 & §12.
class HomeDashboardSummary {
  const HomeDashboardSummary({
    required this.cashBalance,
    required this.activeProductsCount,
    required this.lowStockAlerts,
    required this.activeUserDisplayName,
    this.lastBackupAt,
    this.enableCentralWorkingDate = true,
    this.enableLowStockAlerts = true,
  });

  final Money cashBalance;
  final int activeProductsCount;
  final List<ProductStockSummary> lowStockAlerts;
  final String activeUserDisplayName;
  final DateTime? lastBackupAt;
  final bool enableCentralWorkingDate;
  final bool enableLowStockAlerts;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeDashboardSummary &&
          other.cashBalance == cashBalance &&
          other.activeProductsCount == activeProductsCount &&
          _listEquals(other.lowStockAlerts, lowStockAlerts) &&
          other.activeUserDisplayName == activeUserDisplayName &&
          other.lastBackupAt == lastBackupAt &&
          other.enableCentralWorkingDate == enableCentralWorkingDate &&
          other.enableLowStockAlerts == enableLowStockAlerts;

  @override
  int get hashCode => Object.hash(
    cashBalance,
    activeProductsCount,
    Object.hashAll(lowStockAlerts),
    activeUserDisplayName,
    lastBackupAt,
    enableCentralWorkingDate,
    enableLowStockAlerts,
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
