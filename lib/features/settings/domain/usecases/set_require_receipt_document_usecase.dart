import '../repositories/settings_repository.dart';

/// Persists the `require_receipt_document` policy setting.
class SetRequireReceiptDocumentUseCase {
  const SetRequireReceiptDocumentUseCase(this._repository);

  final SettingsRepository _repository;

  Future<void> call(bool required) =>
      _repository.setRequireReceiptDocument(required);
}
