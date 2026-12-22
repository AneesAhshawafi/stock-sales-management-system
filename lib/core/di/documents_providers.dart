import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/documents/data/datasources/documents_dao.dart';
import '../../features/documents/data/repositories/documents_repository_impl.dart';
import '../../features/documents/data/services/offline_document_image_processor.dart';
import '../../features/documents/data/storage/document_temp_directory_provider.dart';
import '../../features/documents/data/storage/local_document_storage.dart';
import '../../features/documents/domain/repositories/documents_repository.dart';
import '../../features/documents/domain/services/document_image_processor.dart';
import '../../features/documents/domain/services/document_storage_contract.dart';
import '../../features/documents/domain/usecases/commit_pending_document_usecase.dart';
import '../../features/documents/domain/usecases/commit_pending_documents_usecase.dart';
import '../../features/documents/domain/usecases/delete_source_documents_usecase.dart';
import '../../features/documents/domain/usecases/discard_temp_document_usecase.dart';
import '../../features/documents/domain/usecases/get_source_document_usecase.dart';
import '../../features/documents/domain/usecases/get_source_documents_usecase.dart';
import '../../features/documents/domain/usecases/process_document_image_usecase.dart';
import '../../features/documents/domain/usecases/read_document_bytes_usecase.dart';
import '../../features/documents/domain/usecases/resolve_document_path_usecase.dart';
import '../../features/documents/domain/usecases/stage_temporary_document_usecase.dart';
import '../../features/documents/presentation/services/document_media_picker.dart';
import '../../features/documents/presentation/services/pending_camera_recovery_store.dart';
import 'core_providers.dart';

/// Provides the temporary staging directory resolver for scanned documents.
///
/// Override in tests with [FixedTempDirectoryProvider].
final documentTempDirectoryProvider = Provider<DocumentTempDirectoryProvider>(
  (ref) => const PathProviderTempDirectoryProvider(),
);

/// Provides the 100% offline [DocumentImageProcessor].
final documentImageProcessorProvider = Provider<DocumentImageProcessor>(
  (ref) => const OfflineDocumentImageProcessor(),
);

/// Provides the [DocumentMediaPicker] wrapping `image_picker`.
///
Duration? _noRetry(int retryCount, Object error) => null;

/// Override in widget tests to inject synthetic image bytes cleanly.
final documentMediaPickerProvider = Provider<DocumentMediaPicker>(
  (ref) => ImagePickerDocumentMediaPicker(),
);

/// Holds a recovered Android camera capture across Activity recreation until
/// the target attachment field mounts and opens the scanner editor.
final recoveredCameraCaptureProvider =
    NotifierProvider<RecoveredCameraCaptureNotifier, RecoveredCameraCapture?>(
      RecoveredCameraCaptureNotifier.new,
    );

/// Provides [DocumentStorageContract] backed by [AppPaths] and local temp dir.
final documentStorageProvider = FutureProvider<DocumentStorageContract>((
  ref,
) async {
  final paths = await ref.watch(appPathsProvider.future);
  final tempDirProvider = ref.watch(documentTempDirectoryProvider);
  final clock = ref.watch(clockProvider);
  return LocalDocumentStorage(
    appPaths: paths,
    tempDirectoryProvider: tempDirProvider,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [DocumentsDao] backed by [AppDatabase].
final documentsDaoProvider = FutureProvider<DocumentsDao>((ref) async {
  final appDb = await ref.watch(appDatabaseProvider.future);
  return DocumentsDao(appDb);
}, retry: _noRetry);

/// Provides [DocumentsRepository] supporting unlimited attachments per operation.
final documentsRepositoryProvider = FutureProvider<DocumentsRepository>((
  ref,
) async {
  final dao = await ref.watch(documentsDaoProvider.future);
  final storage = await ref.watch(documentStorageProvider.future);
  final txRunner = await ref.watch(transactionRunnerProvider.future);
  final clock = ref.watch(clockProvider);
  return DocumentsRepositoryImpl(
    dao: dao,
    storage: storage,
    transactionRunner: txRunner,
    clock: clock,
  );
}, retry: _noRetry);

/// Provides [ProcessDocumentImageUseCase].
final processDocumentImageUseCaseProvider =
    Provider<ProcessDocumentImageUseCase>(
      (ref) => ProcessDocumentImageUseCase(
        ref.watch(documentImageProcessorProvider),
      ),
    );

/// Provides [StageTemporaryDocumentUseCase].
final stageTemporaryDocumentUseCaseProvider =
    FutureProvider<StageTemporaryDocumentUseCase>((ref) async {
      final storage = await ref.watch(documentStorageProvider.future);
      return StageTemporaryDocumentUseCase(storage);
    }, retry: _noRetry);

/// Provides [DiscardTempDocumentUseCase].
final discardTempDocumentUseCaseProvider =
    FutureProvider<DiscardTempDocumentUseCase>((ref) async {
      final storage = await ref.watch(documentStorageProvider.future);
      return DiscardTempDocumentUseCase(storage);
    }, retry: _noRetry);

/// Provides [CommitPendingDocumentUseCase].
final commitPendingDocumentUseCaseProvider =
    FutureProvider<CommitPendingDocumentUseCase>((ref) async {
      final repo = await ref.watch(documentsRepositoryProvider.future);
      return CommitPendingDocumentUseCase(repo);
    }, retry: _noRetry);

/// Provides [CommitPendingDocumentsUseCase].
final commitPendingDocumentsUseCaseProvider =
    FutureProvider<CommitPendingDocumentsUseCase>((ref) async {
      final repo = await ref.watch(documentsRepositoryProvider.future);
      return CommitPendingDocumentsUseCase(repo);
    }, retry: _noRetry);

/// Provides [GetSourceDocumentUseCase].
final getSourceDocumentUseCaseProvider =
    FutureProvider<GetSourceDocumentUseCase>((ref) async {
      final repo = await ref.watch(documentsRepositoryProvider.future);
      return GetSourceDocumentUseCase(repo);
    }, retry: _noRetry);

/// Provides [GetSourceDocumentsUseCase].
final getSourceDocumentsUseCaseProvider =
    FutureProvider<GetSourceDocumentsUseCase>((ref) async {
      final repo = await ref.watch(documentsRepositoryProvider.future);
      return GetSourceDocumentsUseCase(repo);
    }, retry: _noRetry);

/// Provides [DeleteSourceDocumentsUseCase].
final deleteSourceDocumentsUseCaseProvider =
    FutureProvider<DeleteSourceDocumentsUseCase>((ref) async {
      final repo = await ref.watch(documentsRepositoryProvider.future);
      return DeleteSourceDocumentsUseCase(repo);
    }, retry: _noRetry);

/// Provides [ReadDocumentBytesUseCase].
final readDocumentBytesUseCaseProvider =
    FutureProvider<ReadDocumentBytesUseCase>((ref) async {
      final storage = await ref.watch(documentStorageProvider.future);
      return ReadDocumentBytesUseCase(storage);
    }, retry: _noRetry);

/// Provides [ResolveDocumentPathUseCase].
final resolveDocumentPathUseCaseProvider =
    FutureProvider<ResolveDocumentPathUseCase>((ref) async {
      final storage = await ref.watch(documentStorageProvider.future);
      return ResolveDocumentPathUseCase(storage);
    }, retry: _noRetry);
