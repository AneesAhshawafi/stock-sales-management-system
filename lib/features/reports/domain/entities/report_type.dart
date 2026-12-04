/// Supported daily report types in the Reports feature.
enum ReportType {
  dailyFinancial('التقرير المالي اليومي'),
  dailyInventory('تقرير حركة المخزون اليومي');

  const ReportType(this.arabicTitle);

  /// User-facing Arabic title.
  final String arabicTitle;
}
