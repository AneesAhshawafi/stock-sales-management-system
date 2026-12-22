import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/di/cashbox_providers.dart';
import 'package:stock_sales_management_system/core/di/core_providers.dart';
import 'package:stock_sales_management_system/core/di/documents_providers.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/core/domain/clock.dart';
import 'package:stock_sales_management_system/core/domain/money.dart';
import 'package:stock_sales_management_system/core/domain/transaction_runner.dart';
import 'package:stock_sales_management_system/core/presentation/providers/working_date_provider.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_theme.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/widgets.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_direction.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_ledger_entry.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_outflow_batch_item_input.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_status.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cash_transaction_type.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/entities/cashbox_validation_messages.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/repositories/cashbox_repository.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_cash_ledger_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_cash_transaction_details_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/get_current_cash_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/has_cash_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_bank_deposit_batch_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_bank_deposit_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_expense_batch_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_expense_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/post_cash_opening_balance_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/reverse_cash_transaction_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/domain/usecases/update_cash_transaction_usecase.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/bank_deposit_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_expense_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_opening_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cash_transaction_details_screen.dart';
import 'package:stock_sales_management_system/features/cashbox/presentation/screens/cashbox_screen.dart';
import 'package:stock_sales_management_system/features/documents/data/services/offline_document_image_processor.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_attachment.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_source_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_type.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/pending_document_draft.dart';
import 'package:stock_sales_management_system/features/documents/domain/services/document_storage_contract.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/discard_temp_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/read_document_bytes_usecase.dart';
import 'package:stock_sales_management_system/features/documents/domain/usecases/stage_temporary_document_usecase.dart';
import 'package:stock_sales_management_system/features/documents/presentation/services/document_media_picker.dart';
import 'package:stock_sales_management_system/features/documents/presentation/widgets/document_preview_dialog.dart';

class _FixedClock implements Clock {
  const _FixedClock(this.nowValue);

  final DateTime nowValue;

  @override
  DateTime now() => nowValue;
}

Uint8List _syntheticPng({int r = 20, int g = 110, int b = 220}) {
  final image = img.Image(width: 40, height: 30, numChannels: 3);
  for (final pxl in image) {
    pxl
      ..r = r
      ..g = g
      ..b = b;
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _InMemoryDocumentStorage implements DocumentStorageContract {
  final Map<String, Uint8List> tempFiles = <String, Uint8List>{};
  final Map<String, Uint8List> committedFiles = <String, Uint8List>{};
  int _counter = 0;

  @override
  String allocateRelativeDocumentPath({DateTime? createdAt}) =>
      'documents/2026/12/doc_${++_counter}.jpg';

  @override
  Future<String> commitTempDocument({
    required String tempFilePath,
    DateTime? createdAt,
    String? targetRelativePath,
  }) async {
    final rel = targetRelativePath ?? allocateRelativeDocumentPath();
    committedFiles[rel] = tempFiles.remove(tempFilePath) ?? Uint8List(0);
    return rel;
  }

  @override
  Future<void> deleteTempDocument(String tempFilePath) async {
    tempFiles.remove(tempFilePath);
  }

  @override
  Future<void> deleteCommittedDocument(String relativePath) async {
    committedFiles.remove(relativePath);
  }

  @override
  Future<bool> documentExists(String pathOrRelativePath) async =>
      tempFiles.containsKey(pathOrRelativePath) ||
      committedFiles.containsKey(pathOrRelativePath);

  @override
  Future<Uint8List?> readDocumentBytes(String pathOrRelativePath) async =>
      tempFiles[pathOrRelativePath] ?? committedFiles[pathOrRelativePath];

  @override
  String resolveAbsolutePath(String relativePath) => '/memory/$relativePath';

  @override
  Future<String> stageTempDocument({
    required Uint8List bytes,
    String extension = 'jpg',
  }) async {
    final path = '/tmp/staged_${++_counter}.$extension';
    tempFiles[path] = bytes;
    return path;
  }
}

class _FakeMediaPicker implements DocumentMediaPicker {
  _FakeMediaPicker(this.media);

  final PickedDocumentMedia media;

  @override
  Future<PickedDocumentMedia?> pickDocument(DocumentMediaSource source) async =>
      media;

  @override
  Future<PickedDocumentMedia?> retrieveLostDocument() async => null;
}

class _FakeCashboxRepository implements CashboxRepository {
  _FakeCashboxRepository(this._docStorage);

  final _InMemoryDocumentStorage _docStorage;
  final List<CashLedgerEntry> entries = <CashLedgerEntry>[];
  int _nextId = 1;
  int _nextDocId = 1;

  @override
  Future<int> getActiveUserId({TransactionContext? tx}) async => 1;

  @override
  Future<Money> getCurrentBalance({TransactionContext? tx}) async {
    var total = 0;
    for (final entry in entries) {
      if (entry.status == CashTransactionStatus.posted ||
          entry.status == CashTransactionStatus.reversed) {
        total += entry.direction == CashDirection.inDirection
            ? entry.amount.minorAmount
            : -entry.amount.minorAmount;
      }
    }
    return Money(total);
  }

  @override
  Future<bool> hasOpeningBalance({TransactionContext? tx}) async {
    return entries.any(
      (e) =>
          e.transactionType == CashTransactionType.opening &&
          (e.status == CashTransactionStatus.posted ||
              e.status == CashTransactionStatus.reversed),
    );
  }

  @override
  Future<CashLedgerEntry> postOpeningBalance({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    if (await hasOpeningBalance()) {
      throw const DuplicateOpeningBalanceFailure(
        target: OpeningBalanceTarget.cashbox,
      );
    }
    final before = await getCurrentBalance();
    final after = before + amount;
    final entry = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.opening,
      direction: CashDirection.inDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: null,
      reversedId: null,
      balanceBefore: before,
      balanceAfter: after,
      createdByUserId: createdByUserId ?? 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<CashLedgerEntry> postExpense({
    required Money amount,
    required DateTime occurredAt,
    required String description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) => _postOutflow(
    type: CashTransactionType.expense,
    amount: amount,
    occurredAt: occurredAt,
    description: description,
    documentDraft:
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first),
    adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
    createdByUserId: createdByUserId,
  );

  @override
  Future<List<CashLedgerEntry>> postExpenseBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final created = <CashLedgerEntry>[];
    for (final item in items) {
      created.add(
        await postExpense(
          amount: item.amount,
          occurredAt: occurredAt,
          description: item.description ?? '',
          documentDrafts: item.documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
          createdByUserId: createdByUserId,
          tx: tx,
        ),
      );
    }
    return created;
  }

  @override
  Future<CashLedgerEntry> postBankDeposit({
    required Money amount,
    required DateTime occurredAt,
    String? description,
    PendingDocumentDraft? documentDraft,
    List<PendingDocumentDraft> documentDrafts = const <PendingDocumentDraft>[],
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) => _postOutflow(
    type: CashTransactionType.bankDeposit,
    amount: amount,
    occurredAt: occurredAt,
    description: description,
    documentDraft:
        documentDraft ?? (documentDrafts.isEmpty ? null : documentDrafts.first),
    adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
    createdByUserId: createdByUserId,
  );

  @override
  Future<List<CashLedgerEntry>> postBankDepositBatch({
    required List<CashOutflowBatchItemInput> items,
    required DateTime occurredAt,
    required bool adoptZeroOpeningIfMissing,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final created = <CashLedgerEntry>[];
    for (final item in items) {
      created.add(
        await postBankDeposit(
          amount: item.amount,
          occurredAt: occurredAt,
          description: item.description,
          documentDrafts: item.documentDrafts,
          adoptZeroOpeningIfMissing: adoptZeroOpeningIfMissing,
          createdByUserId: createdByUserId,
          tx: tx,
        ),
      );
    }
    return created;
  }

  @override
  Future<CashLedgerEntry?> getCashTransactionDetails(
    int transactionId, {
    TransactionContext? tx,
  }) async {
    final all = await getCashLedger();
    for (final entry in all) {
      if (entry.id == transactionId) return entry;
    }
    return null;
  }

  @override
  Future<CashLedgerEntry> updateCashTransaction({
    required int transactionId,
    required Money amount,
    required DateTime occurredAt,
    String? description,
    List<PendingDocumentDraft> addedDocuments = const <PendingDocumentDraft>[],
    List<int> removedDocumentIds = const <int>[],
    TransactionContext? tx,
  }) async {
    final idx = entries.indexWhere((e) => e.id == transactionId);
    if (idx == -1) throw const NotFoundFailure();
    final updated = entries[idx].copyWith(
      amount: amount,
      occurredAt: occurredAt,
      description: description,
      clearDescription: description == null,
    );
    entries[idx] = updated;
    return (await getCashTransactionDetails(transactionId))!;
  }

  Future<CashLedgerEntry> _postOutflow({
    required CashTransactionType type,
    required Money amount,
    required DateTime occurredAt,
    required String? description,
    required PendingDocumentDraft? documentDraft,
    required bool adoptZeroOpeningIfMissing,
    required int? createdByUserId,
  }) async {
    if (!await hasOpeningBalance()) {
      if (!adoptZeroOpeningIfMissing) {
        throw const ZeroOpeningConfirmationRequiredFailure(
          target: OpeningBalanceTarget.cashbox,
        );
      }
      entries.add(
        CashLedgerEntry(
          id: _nextId++,
          transactionType: CashTransactionType.opening,
          direction: CashDirection.inDirection,
          occurredAt: occurredAt,
          amount: Money.zero,
          description: 'رصيد افتتاحي صفري تلقائي',
          saleId: null,
          reversedId: null,
          balanceBefore: Money.zero,
          balanceAfter: Money.zero,
          createdByUserId: createdByUserId ?? 1,
          createdByDisplayName: 'المستخدم الرئيسي',
          status: CashTransactionStatus.posted,
          createdAt: occurredAt,
        ),
      );
    }

    final balance = await getCurrentBalance();
    if (balance < amount) {
      throw InsufficientCashFailure(
        availableBalance: balance,
        requestedAmount: amount,
      );
    }

    final id = _nextId++;
    DocumentAttachment? attachment;
    if (documentDraft != null) {
      final relPath = await _docStorage.commitTempDocument(
        tempFilePath: documentDraft.tempFilePath,
      );
      attachment = DocumentAttachment(
        id: _nextDocId++,
        sourceType: DocumentSourceType.cashTransaction,
        sourceId: id,
        documentType: documentDraft.documentType,
        relativePath: relPath,
        originalFileName: documentDraft.originalFileName,
        createdAt: occurredAt,
      );
    }

    final entry = CashLedgerEntry(
      id: id,
      transactionType: type,
      direction: CashDirection.outDirection,
      occurredAt: occurredAt,
      amount: amount,
      description: description,
      saleId: null,
      reversedId: null,
      balanceBefore: balance,
      balanceAfter: balance - amount,
      createdByUserId: createdByUserId ?? 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
      attachment: attachment,
    );
    entries.add(entry);
    return entry;
  }

  @override
  Future<CashLedgerEntry> recordSaleCashEntry({
    required int saleId,
    required Money amount,
    required DateTime occurredAt,
    required String description,
    required int createdByUserId,
    required bool adoptZeroOpeningIfMissing,
    required TransactionContext tx,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<CashLedgerEntry> updateSaleCashEntry({
    required int saleId,
    required Money newAmount,
    required DateTime occurredAt,
    String? description,
    required TransactionContext tx,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<CashLedgerEntry> reverseCashTransaction({
    required int transactionId,
    required DateTime occurredAt,
    String? reason,
    int? createdByUserId,
    TransactionContext? tx,
  }) async {
    final idx = entries.indexWhere((e) => e.id == transactionId);
    if (idx == -1) throw const NotFoundFailure();
    final original = entries[idx];
    if (original.status == CashTransactionStatus.reversed) {
      throw const AlreadyReversedFailure();
    }
    final balance = await getCurrentBalance();
    final flipped = original.direction.flipped;
    if (flipped == CashDirection.outDirection && balance < original.amount) {
      throw InsufficientCashFailure(
        availableBalance: balance,
        requestedAmount: original.amount,
      );
    }
    entries[idx] = original.copyWith(status: CashTransactionStatus.reversed);
    final correction = CashLedgerEntry(
      id: _nextId++,
      transactionType: CashTransactionType.correction,
      direction: flipped,
      occurredAt: occurredAt,
      amount: original.amount,
      description: 'عكس (${original.transactionType.arabicLabel})',
      saleId: null,
      reversedId: original.id,
      balanceBefore: balance,
      balanceAfter: flipped == CashDirection.inDirection
          ? balance + original.amount
          : balance - original.amount,
      createdByUserId: createdByUserId ?? 1,
      createdByDisplayName: 'المستخدم الرئيسي',
      status: CashTransactionStatus.posted,
      createdAt: occurredAt,
    );
    entries.add(correction);
    return correction;
  }

  @override
  Future<CashLedgerEntry> reverseSaleCashEntry({
    required int saleId,
    required DateTime occurredAt,
    String? reason,
    required int createdByUserId,
    required TransactionContext tx,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<List<CashLedgerEntry>> getCashLedger({
    CashTransactionType? type,
    DateTime? day,
    int limit = 50,
    int offset = 0,
    TransactionContext? tx,
  }) async {
    final sorted = List<CashLedgerEntry>.from(entries)
      ..sort((a, b) {
        final cmp = a.occurredAt.compareTo(b.occurredAt);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    var running = 0;
    final recomputed = <CashLedgerEntry>[];
    for (final e in sorted) {
      final before = running;
      final after = e.direction == CashDirection.inDirection
          ? before + e.amount.minorAmount
          : before - e.amount.minorAmount;
      running = after;
      if (type != null && e.transactionType != type) continue;
      recomputed.add(
        e.copyWith(balanceBefore: Money(before), balanceAfter: Money(after)),
      );
    }
    return recomputed.skip(offset).take(limit).toList(growable: false);
  }
}

class _WidgetHarness {
  _WidgetHarness() {
    docStorage = _InMemoryDocumentStorage();
    repo = _FakeCashboxRepository(docStorage);
    clock = _FixedClock(DateTime(2026, 12, 4, 14, 0));
    picker = _FakeMediaPicker(
      PickedDocumentMedia(
        bytes: _syntheticPng(),
        originalFileName: 'deposit_slip.png',
        source: DocumentMediaSource.camera,
      ),
    );
  }

  late final _InMemoryDocumentStorage docStorage;
  late final _FakeCashboxRepository repo;
  late final _FixedClock clock;
  late final _FakeMediaPicker picker;

  Widget wrapScreen(Widget child, {DateTime? initialWorkingDate}) {
    return ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(clock),
        if (initialWorkingDate != null)
          centralWorkingDateProvider.overrideWith(
            () => _FixedWorkingDateNotifier(initialWorkingDate),
          ),
        documentStorageProvider.overrideWith((_) async => docStorage),
        documentImageProcessorProvider.overrideWithValue(
          const OfflineDocumentImageProcessor(useIsolate: false),
        ),
        documentMediaPickerProvider.overrideWithValue(picker),
        stageTemporaryDocumentUseCaseProvider.overrideWith(
          (_) async => StageTemporaryDocumentUseCase(docStorage),
        ),
        discardTempDocumentUseCaseProvider.overrideWith(
          (_) async => DiscardTempDocumentUseCase(docStorage),
        ),
        readDocumentBytesUseCaseProvider.overrideWith(
          (_) async => ReadDocumentBytesUseCase(docStorage),
        ),
        getCurrentCashBalanceUseCaseProvider.overrideWith(
          (_) async => GetCurrentCashBalanceUseCase(repo),
        ),
        hasCashOpeningBalanceUseCaseProvider.overrideWith(
          (_) async => HasCashOpeningBalanceUseCase(repo),
        ),
        getCashLedgerUseCaseProvider.overrideWith(
          (_) async => GetCashLedgerUseCase(repo),
        ),
        postCashOpeningBalanceUseCaseProvider.overrideWith(
          (_) async => PostCashOpeningBalanceUseCase(repo, clock),
        ),
        postCashExpenseUseCaseProvider.overrideWith(
          (_) async => PostCashExpenseUseCase(repo, clock),
        ),
        postCashExpenseBatchUseCaseProvider.overrideWith(
          (_) async => PostCashExpenseBatchUseCase(repo, clock),
        ),
        postBankDepositUseCaseProvider.overrideWith(
          (_) async => PostBankDepositUseCase(repo, clock),
        ),
        postBankDepositBatchUseCaseProvider.overrideWith(
          (_) async => PostBankDepositBatchUseCase(repo, clock),
        ),
        getCashTransactionDetailsUseCaseProvider.overrideWith(
          (_) async => GetCashTransactionDetailsUseCase(repo),
        ),
        updateCashTransactionUseCaseProvider.overrideWith(
          (_) async => UpdateCashTransactionUseCase(repo),
        ),
        reverseCashTransactionUseCaseProvider.overrideWith(
          (_) async => ReverseCashTransactionUseCase(repo, clock),
        ),
      ],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light,
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );
  }
}

void main() {
  group('Cashbox widget tests', () {
    testWidgets(
      'CashboxScreen shows #2563EB balance card, hides opening button after opening, renders semantic badges, before/after balances, thumbnail preview, and reversal without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final harness = _WidgetHarness();
        await tester.pumpWidget(harness.wrapScreen(const CashboxScreen()));
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(CashboxScreen))),
          TextDirection.rtl,
        );

        // Balance card uses #2563EB (AppColors.primary) and displays title & balance.
        final balanceCard = tester.widget<AppCard>(
          find.byKey(const ValueKey<String>('cashbox-balance-card')),
        );
        expect(balanceCard.backgroundColor, AppColors.primary);
        expect(find.text('رصيد الخزنة الحالي'), findsOneWidget);
        expect(find.text('0 ر.ي'), findsWidgets);

        // Opening button is visible when opening is not yet recorded, plus
        // expense & deposit buttons; NO manual sale entry button exists.
        expect(
          find.byKey(const ValueKey<String>('cashbox-opening-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('cashbox-new-expense-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('cashbox-bank-deposit-button')),
          findsOneWidget,
        );
        expect(find.text('بيع جديد'), findsNothing);

        // Navigate to CashOpeningScreen and record 25,000 YER.
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-opening-button')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(CashOpeningScreen), findsOneWidget);

        await tester.enterText(
          find.descendant(
            of: find.byKey(
              const ValueKey<String>('cashbox-opening-amount-field'),
            ),
            matching: find.byType(TextFormField),
          ),
          '25000',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-opening-submit-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('cashbox-opening-submit-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-opening-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(CashboxScreen), findsOneWidget);
        expect(find.text('25,000 ر.ي'), findsWidgets);
        // Opening button is hidden now that opening has been recorded.
        expect(
          find.byKey(const ValueKey<String>('cashbox-opening-button')),
          findsNothing,
        );

        // Seed an expense and a bank deposit with attached slip image.
        await harness.repo.postExpense(
          amount: const Money(5000),
          occurredAt: DateTime(2026, 12, 4, 15, 0),
          description: 'فواتير كهرباء',
          adoptZeroOpeningIfMissing: false,
        );
        final stagedPath = await harness.docStorage.stageTempDocument(
          bytes: _syntheticPng(r: 10, g: 160, b: 80),
        );
        await harness.repo.postBankDeposit(
          amount: const Money(10000),
          occurredAt: DateTime(2026, 12, 4, 16, 0),
          description: 'إيداع البنك الأهلي',
          documentDraft: PendingDocumentDraft(
            tempFilePath: stagedPath,
            documentType: DocumentType.bankDepositSlip,
            originalFileName: 'bank_slip.png',
          ),
          adoptZeroOpeningIfMissing: false,
        );

        await tester.tap(find.byTooltip('تحديث'));
        await tester.pumpAndSettle();

        // Semantic direction badges and before/after balances appear cleanly.
        expect(find.text('مبلغ داخل'), findsWidgets);
        expect(find.text('الرصيد قبل'), findsWidgets);
        expect(find.text('الرصيد بعد'), findsWidgets);
        expect(find.text('المستخدم الرئيسي'), findsWidgets);

        await tester.scrollUntilVisible(
          find.text('فواتير كهرباء'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('مبلغ خارج'), findsWidgets);
        expect(find.text('20,000 ر.ي'), findsWidgets);

        // Document thumbnail renders and tapping preview opens DocumentPreviewDialog.
        await tester.scrollUntilVisible(
          find.text('معاينة'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('10,000 ر.ي'), findsWidgets);
        expect(
          find.byKey(const Key('document_attachment_thumbnail')),
          findsOneWidget,
        );
        await tester.tap(find.text('معاينة'));
        await tester.pumpAndSettle();
        expect(find.byType(DocumentPreviewDialog), findsOneWidget);
        await tester.tap(find.byTooltip('إغلاق'));
        await tester.pumpAndSettle();

        // Attempting to reverse opening (id=1, 25,000) when balance is 10,000
        // shows insufficient-cash message and preserves balance.
        final openingCard = find.byKey(const ValueKey<int>(1));
        await tester.scrollUntilVisible(
          openingCard,
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        final openingReverseBtn = find.descendant(
          of: openingCard,
          matching: find.text('عكس/تصحيح'),
        );
        await tester.ensureVisible(openingReverseBtn);
        await tester.pumpAndSettle();
        await tester.tap(openingReverseBtn);
        await tester.pumpAndSettle();
        expect(find.text('عكس وتصحيح العملية'), findsOneWidget);
        await tester.tap(find.widgetWithText(DangerButton, 'تأكيد'));
        await tester.pumpAndSettle();
        // Verify balance remained 10,000 (opening reversal was rejected) and
        // no correction entry was added yet.
        expect(harness.repo.entries, hasLength(3));
        expect(await harness.repo.getCurrentBalance(), const Money(10000));

        // Reverse the 5,000 expense (id=2) -> restores balance to 15,000 YER
        // and adds a 'تصحيح' entry with 'مبلغ داخل' and updated running balances.
        final expenseCard = find.byKey(const ValueKey<int>(2));
        final expenseReverseBtn = find.descendant(
          of: expenseCard,
          matching: find.text('عكس/تصحيح'),
        );
        await tester.scrollUntilVisible(
          expenseReverseBtn,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(expenseReverseBtn);
        await tester.pumpAndSettle();
        await tester.tap(expenseReverseBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(DangerButton, 'تأكيد'));
        await tester.pumpAndSettle();

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        expect(find.text('15,000 ر.ي'), findsWidgets);

        final expenseChip = find.widgetWithText(ChoiceChip, 'مصروف');
        await tester.ensureVisible(expenseChip);
        await tester.pumpAndSettle();
        await tester.tap(expenseChip);
        await tester.pumpAndSettle();
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
        await tester.pumpAndSettle();
        expect(find.text('معكوسة'), findsOneWidget);

        await tester.drag(find.byType(CustomScrollView), const Offset(0, 200));
        await tester.pumpAndSettle();
        final correctionChip = find.widgetWithText(ChoiceChip, 'تصحيح');
        await tester.ensureVisible(correctionChip);
        await tester.pumpAndSettle();
        await tester.tap(correctionChip);
        await tester.pumpAndSettle();
        expect(find.text('تصحيح'), findsWidgets);
        expect(find.text('مبلغ داخل'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CashExpenseScreen validates <= 0 amount, empty description, zero-opening dialog, and insufficient cash error',
      (tester) async {
        final harness = _WidgetHarness();
        await tester.pumpWidget(harness.wrapScreen(const CashExpenseScreen()));
        await tester.pumpAndSettle();

        // Empty submission validates both amount > 0 and description.
        final submitBtn = find.byKey(
          const ValueKey<String>('cashbox-submit-button'),
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(
          find.text(AppErrorMessages.amountMustBePositive),
          findsOneWidget,
        );
        expect(
          find.text(CashboxValidationMessages.emptyExpenseDescription),
          findsOneWidget,
        );

        // Zero amount rejected.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-amount-field')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field')),
            matching: find.byType(TextFormField),
          ),
          '0',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-description-field')),
            matching: find.byType(TextFormField),
          ),
          'مصروف تشغيل',
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(
          find.text(AppErrorMessages.amountMustBePositive),
          findsOneWidget,
        );

        // Positive amount when no opening exists triggers ZeroOpening confirmation dialog.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-amount-field')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field')),
            matching: find.byType(TextFormField),
          ),
          '500',
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(
          find.text(AppErrorMessages.cashboxZeroOpeningConfirmation),
          findsOneWidget,
        );

        // Confirming zero-opening adopts 0 -> then hits insufficient cash message.
        await tester.tap(find.widgetWithText(PrimaryButton, 'متابعة'));
        await tester.pumpAndSettle();
        expect(find.text(AppErrorMessages.insufficientCash), findsOneWidget);
      },
    );

    testWidgets(
      'BankDepositScreen attaches scanned deposit slip and posts deposit cleanly',
      (tester) async {
        final harness = _WidgetHarness();
        await harness.repo.postOpeningBalance(
          amount: const Money(50000),
          occurredAt: DateTime(2026, 12, 4, 9, 0),
        );

        await tester.pumpWidget(harness.wrapScreen(const BankDepositScreen()));
        await tester.pumpAndSettle();

        expect(find.text('50,000 ر.ي'), findsOneWidget);
        expect(find.text('صورة سند الإيداع البنكي (اختياري)'), findsOneWidget);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field')),
            matching: find.byType(TextFormField),
          ),
          '20000',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-description-field')),
            matching: find.byType(TextFormField),
          ),
          'إيداع يومي',
        );

        // Attach deposit slip via scanner flow.
        await tester.scrollUntilVisible(
          find.text('تصوير مستند'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('تصوير مستند'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('تصوير مستند'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('اعتماد الصورة'));
        await tester.pumpAndSettle();
        expect(find.text('إيصال إيداع بنكي'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(await harness.repo.getCurrentBalance(), const Money(30000));
        expect(harness.repo.entries.last.attachment, isNotNull);
        expect(
          harness.repo.entries.last.attachment!.documentType,
          DocumentType.bankDepositSlip,
        );
      },
    );

    testWidgets(
      'CashExpenseScreen posts batch expenses in one step using central working date',
      (tester) async {
        final harness = _WidgetHarness();
        await harness.repo.postOpeningBalance(
          amount: const Money(50000),
          occurredAt: DateTime(2026, 12, 1, 8, 0),
        );

        await tester.pumpWidget(
          harness.wrapScreen(
            const CashExpenseScreen(),
            initialWorkingDate: DateTime(2026, 12, 2),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('2026-12-02'), findsWidgets);

        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field')),
            matching: find.byType(TextFormField),
          ),
          '3000',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-description-field')),
            matching: find.byType(TextFormField),
          ),
          'نقل بضاعة',
        );

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-add-batch-item')),
          200,
          scrollable: scrollable,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('cashbox-add-batch-item')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-add-batch-item')),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('مصروف #2'),
          -200,
          scrollable: scrollable,
        );
        expect(find.text('مصروف #2'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('cashbox-amount-field-1')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field-1')),
            matching: find.byType(TextFormField),
          ),
          '2000',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(
              const ValueKey<String>('cashbox-description-field-1'),
            ),
            matching: find.byType(TextFormField),
          ),
          'قرطاسية',
        );

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
          200,
          scrollable: scrollable,
        );
        await tester.drag(scrollable, const Offset(0, -80));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(await harness.repo.getCurrentBalance(), const Money(45000));
        expect(harness.repo.entries, hasLength(3));
        expect(harness.repo.entries[1].occurredAt.day, 2);
        expect(harness.repo.entries[2].description, 'قرطاسية');
      },
    );

    testWidgets(
      'tapping cashbox entry opens CashTransactionDetailsScreen and supports direct edit',
      (tester) async {
        final harness = _WidgetHarness();
        await harness.repo.postOpeningBalance(
          amount: const Money(50000),
          occurredAt: DateTime(2026, 12, 4, 8, 0),
        );
        await harness.repo.postExpense(
          amount: const Money(5000),
          occurredAt: DateTime(2026, 12, 4, 9, 0),
          description: 'مصروف صيانة',
          adoptZeroOpeningIfMissing: false,
        );

        await tester.pumpWidget(harness.wrapScreen(const CashboxScreen()));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('مصروف صيانة'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('مصروف صيانة'));
        await tester.pumpAndSettle();

        expect(find.byType(CashTransactionDetailsScreen), findsOneWidget);
        expect(find.text('تعديل العملية'), findsOneWidget);

        await tester.tap(find.text('تعديل العملية'));
        await tester.pumpAndSettle();

        expect(find.byType(CashExpenseScreen), findsOneWidget);
        await tester.enterText(
          find.descendant(
            of: find.byKey(const ValueKey<String>('cashbox-amount-field')),
            matching: find.byType(TextFormField),
          ),
          '8000',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -80));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('cashbox-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(await harness.repo.getCurrentBalance(), const Money(42000));
      },
    );
  });
}

class _FixedWorkingDateNotifier extends CentralWorkingDateNotifier {
  _FixedWorkingDateNotifier(this._fixed);

  final DateTime _fixed;

  @override
  DateTime build() => _fixed;
}
