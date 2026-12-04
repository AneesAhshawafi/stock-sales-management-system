import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/reports_providers.dart';

import '../../domain/entities/daily_financial_report.dart';
import '../../domain/entities/daily_inventory_report.dart';
import '../../domain/entities/report_type.dart';

/// UI state for [ReportsScreen] holding the selected date, report type,
/// loaded report snapshot, and PDF export progress.
class ReportsViewState {
  const ReportsViewState({
    required this.selectedDate,
    required this.selectedType,
    this.financialReport,
    this.inventoryReport,
    this.isExporting = false,
  });

  final DateTime selectedDate;
  final ReportType selectedType;
  final DailyFinancialReport? financialReport;
  final DailyInventoryReport? inventoryReport;
  final bool isExporting;

  ReportsViewState copyWith({
    DateTime? selectedDate,
    ReportType? selectedType,
    DailyFinancialReport? financialReport,
    DailyInventoryReport? inventoryReport,
    bool? isExporting,
    bool clearReports = false,
  }) {
    return ReportsViewState(
      selectedDate: selectedDate ?? this.selectedDate,
      selectedType: selectedType ?? this.selectedType,
      financialReport: clearReports
          ? null
          : (financialReport ?? this.financialReport),
      inventoryReport: clearReports
          ? null
          : (inventoryReport ?? this.inventoryReport),
      isExporting: isExporting ?? this.isExporting,
    );
  }
}

final reportsControllerProvider =
    AsyncNotifierProvider<ReportsController, ReportsViewState>(
      ReportsController.new,
    );

class ReportsController extends AsyncNotifier<ReportsViewState> {
  @override
  Future<ReportsViewState> build() async {
    ref.watch(inventoryVersionProvider);
    ref.watch(cashboxVersionProvider);
    ref.watch(salesVersionProvider);
    ref.watch(settingsVersionProvider);
    final now = ref.read(clockProvider).now();
    final initialDate = DateTime(now.year, now.month, now.day);
    return _loadReport(
      selectedDate: initialDate,
      selectedType: ReportType.dailyFinancial,
    );
  }

  Future<ReportsViewState> _loadReport({
    required DateTime selectedDate,
    required ReportType selectedType,
  }) async {
    switch (selectedType) {
      case ReportType.dailyFinancial:
        final useCase = await ref.read(
          getDailyFinancialReportUseCaseProvider.future,
        );
        final report = await useCase(selectedDate);
        return ReportsViewState(
          selectedDate: selectedDate,
          selectedType: selectedType,
          financialReport: report,
        );
      case ReportType.dailyInventory:
        final useCase = await ref.read(
          getDailyInventoryReportUseCaseProvider.future,
        );
        final report = await useCase(selectedDate);
        return ReportsViewState(
          selectedDate: selectedDate,
          selectedType: selectedType,
          inventoryReport: report,
        );
    }
  }

  Future<void> setDate(DateTime date) async {
    final normalized = DateTime(date.year, date.month, date.day);
    final current = state.value;
    final type = current?.selectedType ?? ReportType.dailyFinancial;
    state = const AsyncLoading<ReportsViewState>();
    state = await AsyncValue.guard(
      () => _loadReport(selectedDate: normalized, selectedType: type),
    );
  }

  Future<void> setReportType(ReportType type) async {
    final current = state.value;
    final date = current?.selectedDate ?? ref.read(clockProvider).now();
    state = const AsyncLoading<ReportsViewState>();
    state = await AsyncValue.guard(
      () => _loadReport(selectedDate: date, selectedType: type),
    );
  }

  Future<void> refreshReport() async {
    final current = state.value;
    final date = current?.selectedDate ?? ref.read(clockProvider).now();
    final type = current?.selectedType ?? ReportType.dailyFinancial;
    state = const AsyncLoading<ReportsViewState>();
    state = await AsyncValue.guard(
      () => _loadReport(selectedDate: date, selectedType: type),
    );
  }

  Future<Uint8List> buildPreviewPdfBytes() async {
    final current = state.value;
    if (current == null || current.isExporting) {
      throw StateError('Report is not loaded');
    }

    state = AsyncData<ReportsViewState>(current.copyWith(isExporting: true));
    try {
      final exportUseCase = await ref.read(
        exportReportPdfUseCaseProvider.future,
      );
      return await exportUseCase(
        date: current.selectedDate,
        type: current.selectedType,
        share: false,
      );
    } finally {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData<ReportsViewState>(
          latest.copyWith(isExporting: false),
        );
      }
    }
  }

  Future<void> exportPdf() async {
    final current = state.value;
    if (current == null || current.isExporting) return;

    state = AsyncData<ReportsViewState>(current.copyWith(isExporting: true));
    try {
      final exportUseCase = await ref.read(
        exportReportPdfUseCaseProvider.future,
      );
      await exportUseCase(
        date: current.selectedDate,
        type: current.selectedType,
        share: true,
      );
    } finally {
      final latest = state.value;
      if (latest != null) {
        state = AsyncData<ReportsViewState>(
          latest.copyWith(isExporting: false),
        );
      }
    }
  }
}
