import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/reports/data/datasources/reports_dao.dart';
import '../../features/reports/data/repositories/reports_repository_impl.dart';
import '../../features/reports/data/services/pdf_report_generator.dart';
import '../../features/reports/data/services/share_plus_pdf_export_gateway.dart';
import '../../features/reports/domain/repositories/pdf_export_gateway.dart';
import '../../features/reports/domain/repositories/reports_repository.dart';
import '../../features/reports/domain/usecases/export_report_pdf_usecase.dart';
import '../../features/reports/domain/usecases/get_daily_financial_report_usecase.dart';
import '../../features/reports/domain/usecases/get_daily_inventory_report_usecase.dart';
import 'core_providers.dart';

Duration? _noRetry(int retryCount, Object error) => null;

/// Provides [ReportsDao] backed by [appDatabaseProvider].
final reportsDaoProvider = FutureProvider<ReportsDao>((ref) async {
  final db = await ref.watch(appDatabaseProvider.future);
  return ReportsDao(db);
}, retry: _noRetry);

/// Provides the SQLite-backed [ReportsRepository].
final reportsRepositoryProvider = FutureProvider<ReportsRepository>((
  ref,
) async {
  final dao = await ref.watch(reportsDaoProvider.future);
  return ReportsRepositoryImpl(dao);
}, retry: _noRetry);

/// Provides [PdfReportGenerator] configured with [appPathsProvider].
final pdfReportGeneratorProvider = FutureProvider<PdfReportGenerator>((
  ref,
) async {
  final paths = await ref.watch(appPathsProvider.future);
  return PdfReportGenerator(appPaths: paths);
}, retry: _noRetry);

/// Provides [PdfExportGateway] backed by `package:pdf` and `share_plus`.
final pdfExportGatewayProvider = FutureProvider<PdfExportGateway>((ref) async {
  final generator = await ref.watch(pdfReportGeneratorProvider.future);
  return SharePlusPdfExportGateway(generator);
}, retry: _noRetry);

/// Provides [GetDailyFinancialReportUseCase].
final getDailyFinancialReportUseCaseProvider =
    FutureProvider<GetDailyFinancialReportUseCase>((ref) async {
      final repository = await ref.watch(reportsRepositoryProvider.future);
      return GetDailyFinancialReportUseCase(repository);
    }, retry: _noRetry);

/// Provides [GetDailyInventoryReportUseCase].
final getDailyInventoryReportUseCaseProvider =
    FutureProvider<GetDailyInventoryReportUseCase>((ref) async {
      final repository = await ref.watch(reportsRepositoryProvider.future);
      return GetDailyInventoryReportUseCase(repository);
    }, retry: _noRetry);

/// Provides [ExportReportPdfUseCase].
final exportReportPdfUseCaseProvider = FutureProvider<ExportReportPdfUseCase>((
  ref,
) async {
  final repository = await ref.watch(reportsRepositoryProvider.future);
  final gateway = await ref.watch(pdfExportGatewayProvider.future);
  return ExportReportPdfUseCase(
    repository: repository,
    pdfExportGateway: gateway,
  );
}, retry: _noRetry);
