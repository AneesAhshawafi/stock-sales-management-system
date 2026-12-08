import 'money.dart';
import 'scaled_quantity.dart';

/// Target ledger when enforcing single opening balance and zero-adoption rules.
enum OpeningBalanceTarget { product, cashbox }

/// Canonical Arabic validation & domain error messages specified in
/// `docs/ui_ux_specification.md` §10 and ADRs.
abstract final class AppErrorMessages {
  static const String emptyProductName = 'أدخل اسم المنتج.';
  static const String duplicateProduct = 'يوجد منتج آخر بنفس الاسم.';
  static const String unitRequired = 'اختر وحدة القياس.';
  static const String duplicateUnit = 'وحدة القياس موجودة مسبقاً.';
  static const String emptyWarehouseName = 'أدخل اسم المخزن.';
  static const String duplicateWarehouse = 'يوجد مخزن آخر بنفس الاسم.';
  static const String quantityMustBePositive = 'أدخل كمية أكبر من صفر.';
  static const String quantityMustBeNonNegative =
      'أدخل كمية صحيحة أكبر من أو تساوي صفر.';
  static const String amountMustBePositive = 'أدخل مبلغاً أكبر من صفر.';
  static const String amountMustBeNonNegative =
      'أدخل مبلغاً صحيحاً أكبر من أو يساوي صفر.';
  static const String invalidSellingPrice = 'أدخل سعر بيع صالحاً أكبر من صفر.';
  static const String emptyInvoice = 'أضف صنفاً واحداً على الأقل إلى الفاتورة.';
  static const String insufficientStock =
      'الكمية المطلوبة أكبر من الرصيد المتاح.';
  static const String insufficientCash = 'المبلغ أكبر من رصيد الخزنة.';
  static const String consumableNotSaleable =
      'لا يمكن بيع هذا المنتج لأنه مصنف كمستلزم استهلاكي.';
  static const String inactiveEntity =
      'هذا السجل معطل ولا يمكن استخدامه في عمليات جديدة.';
  static const String duplicateProductOpening =
      'تم تسجيل الرصيد الافتتاحي لهذا المنتج مسبقاً ولا يمكن تكراره.';
  static const String duplicateCashboxOpening =
      'تم تسجيل الرصيد الافتتاحي للخزنة مسبقاً ولا يمكن تكراره.';
  static const String productZeroOpeningConfirmation =
      'لم يُسجّل رصيد افتتاحي لهذا المنتج. سيتم اعتماد صفر كرصيد افتتاحي وحيد ولن يمكن إضافته لاحقاً. هل تريد المتابعة؟';
  static const String cashboxZeroOpeningConfirmation =
      'لم يُسجّل رصيد افتتاحي للخزنة. سيتم اعتماد صفر كرصيد افتتاحي وحيد ولن يمكن إضافته لاحقاً. هل تريد المتابعة؟';
  static const String alreadyReversed = 'تم عكس هذه العملية مسبقاً.';
  static const String cannotDeleteReferencedRecord =
      'لا يمكن حذف سجل مرتبط بعمليات سابقة؛ يمكنك تعطيله بدلاً من ذلك.';
  static const String recordNotFound = 'السجل المطلوب غير موجود.';
  static const String attachmentLimitExceeded =
      'لا يمكن إرفاق أكثر من مستند واحد لكل عملية.';
  static const String documentStorageFailed = 'تعذر حفظ صورة المستند.';
  static const String corruptedBackup =
      'ملف النسخة الاحتياطية تالف أو غير صالح. لم يتم تعديل البيانات الحالية.';
  static const String incompatibleBackupVersion =
      'إصدار النسخة الاحتياطية غير متوافق مع هذا الإصدار من التطبيق.';
  static const String transactionAborted =
      'تعذر حفظ العملية. لم يتم تغيير الأرصدة.';
  static const String unexpected = 'حدث خطأ غير متوقع.';
}

/// Base sealed failure hierarchy for pure-Dart domain and data errors.
///
/// Every subclass carries a user-facing Arabic [message] suitable for display
/// in the presentation layer, a stable [code], and an optional internal [cause].
sealed class AppFailure implements Exception {
  const AppFailure({required this.message, required this.code, this.cause});

  /// User-facing Arabic error message.
  final String message;

  /// Stable programmatic error identifier for tests and diagnostics.
  final String code;

  /// Optional internal exception/error for diagnostics only.
  final Object? cause;

  @override
  String toString() => '$runtimeType(code: $code, message: $message)';
}

/// Product name is blank or missing (`أدخل اسم المنتج.`).
final class EmptyProductNameFailure extends AppFailure {
  const EmptyProductNameFailure({
    super.message = AppErrorMessages.emptyProductName,
    super.cause,
  }) : super(code: 'empty_product_name');
}

/// Product with the same normalized name already exists.
final class DuplicateProductFailure extends AppFailure {
  const DuplicateProductFailure({
    this.productName,
    super.message = AppErrorMessages.duplicateProduct,
    super.cause,
  }) : super(code: 'duplicate_product');

  final String? productName;
}

/// Measurement unit was not selected (`اختر وحدة القياس.`).
final class UnitRequiredFailure extends AppFailure {
  const UnitRequiredFailure({
    super.message = AppErrorMessages.unitRequired,
    super.cause,
  }) : super(code: 'unit_required');
}

/// Measurement unit with the same trimmed name already exists.
final class DuplicateUnitFailure extends AppFailure {
  const DuplicateUnitFailure({
    this.unitName,
    super.message = AppErrorMessages.duplicateUnit,
    super.cause,
  }) : super(code: 'duplicate_unit');

  final String? unitName;
}

/// Warehouse name is blank or missing (`أدخل اسم المخزن.`).
final class EmptyWarehouseNameFailure extends AppFailure {
  const EmptyWarehouseNameFailure({
    super.message = AppErrorMessages.emptyWarehouseName,
    super.cause,
  }) : super(code: 'empty_warehouse_name');
}

/// Warehouse with the same normalized name already exists.
final class DuplicateWarehouseFailure extends AppFailure {
  const DuplicateWarehouseFailure({
    this.warehouseName,
    super.message = AppErrorMessages.duplicateWarehouse,
    super.cause,
  }) : super(code: 'duplicate_warehouse');

  final String? warehouseName;
}

/// Quantity validation failed (default: `أدخل كمية أكبر من صفر.`).
final class InvalidQuantityFailure extends AppFailure {
  const InvalidQuantityFailure({
    super.message = AppErrorMessages.quantityMustBePositive,
    super.cause,
  }) : super(code: 'invalid_quantity');
}

/// Monetary amount validation failed.
final class InvalidAmountFailure extends AppFailure {
  const InvalidAmountFailure({
    super.message = AppErrorMessages.amountMustBePositive,
    super.cause,
  }) : super(code: 'invalid_amount');
}

/// Selling price validation failed.
final class InvalidPriceFailure extends AppFailure {
  const InvalidPriceFailure({
    super.message = AppErrorMessages.invalidSellingPrice,
    super.cause,
  }) : super(code: 'invalid_price');
}

/// Invoice cannot be posted without at least one line item.
final class EmptyInvoiceFailure extends AppFailure {
  const EmptyInvoiceFailure({
    super.message = AppErrorMessages.emptyInvoice,
    super.cause,
  }) : super(code: 'empty_invoice');
}

/// Generic input validation failure when a more specific type does not apply.
final class ValidationFailure extends AppFailure {
  const ValidationFailure({
    required super.message,
    super.code = 'validation_error',
    super.cause,
  });
}

/// Requested issue or sale exceeds available stock balance
/// (`الكمية المطلوبة أكبر من الرصيد المتاح.`).
final class InsufficientStockFailure extends AppFailure {
  const InsufficientStockFailure({
    this.productId,
    this.productName,
    this.availableQuantity,
    this.requestedQuantity,
    super.message = AppErrorMessages.insufficientStock,
    super.cause,
  }) : super(code: 'insufficient_stock');

  final int? productId;
  final String? productName;
  final ScaledQuantity? availableQuantity;
  final ScaledQuantity? requestedQuantity;
}

/// Requested expense or bank deposit exceeds available cashbox balance
/// (`المبلغ أكبر من رصيد الخزنة.`).
final class InsufficientCashFailure extends AppFailure {
  const InsufficientCashFailure({
    this.availableBalance,
    this.requestedAmount,
    this.occurredAt,
    super.message = AppErrorMessages.insufficientCash,
    super.cause,
  }) : super(code: 'insufficient_cash');

  final Money? availableBalance;
  final Money? requestedAmount;
  final DateTime? occurredAt;
}

/// Attempted to sell a product classified as consumable
/// (`لا يمكن بيع هذا المنتج لأنه مصنف كمستلزم استهلاكي.`).
final class ConsumableNotSaleableFailure extends AppFailure {
  const ConsumableNotSaleableFailure({
    this.productId,
    this.productName,
    super.message = AppErrorMessages.consumableNotSaleable,
    super.cause,
  }) : super(code: 'consumable_not_saleable');

  final int? productId;
  final String? productName;
}

/// Operation targets an inactive product, unit, or local user.
final class InactiveEntityFailure extends AppFailure {
  const InactiveEntityFailure({
    super.message = AppErrorMessages.inactiveEntity,
    super.cause,
  }) : super(code: 'inactive_entity');
}

/// Attempted to record a second opening balance for a product or the cashbox.
final class DuplicateOpeningBalanceFailure extends AppFailure {
  const DuplicateOpeningBalanceFailure({
    required this.target,
    this.productId,
    String? message,
    super.cause,
  }) : super(
         code: 'duplicate_opening_balance',
         message:
             message ??
             (target == OpeningBalanceTarget.product
                 ? AppErrorMessages.duplicateProductOpening
                 : AppErrorMessages.duplicateCashboxOpening),
       );

  final OpeningBalanceTarget target;
  final int? productId;
}

/// First stock receipt or cash operation requires explicit user confirmation
/// to adopt `0` as the single opening balance (ADR-003).
final class ZeroOpeningConfirmationRequiredFailure extends AppFailure {
  const ZeroOpeningConfirmationRequiredFailure({
    required this.target,
    this.productId,
    this.productName,
    String? message,
    super.cause,
  }) : super(
         code: 'zero_opening_confirmation_required',
         message:
             message ??
             (target == OpeningBalanceTarget.product
                 ? AppErrorMessages.productZeroOpeningConfirmation
                 : AppErrorMessages.cashboxZeroOpeningConfirmation),
       );

  final OpeningBalanceTarget target;
  final int? productId;
  final String? productName;
}

/// Attempted to reverse a movement, sale, or cash transaction more than once.
final class AlreadyReversedFailure extends AppFailure {
  const AlreadyReversedFailure({
    super.message = AppErrorMessages.alreadyReversed,
    super.cause,
  }) : super(code: 'already_reversed');
}

/// Attempted to delete a product, unit, or user referenced by ledger rows.
final class CannotDeleteReferencedRecordFailure extends AppFailure {
  const CannotDeleteReferencedRecordFailure({
    super.message = AppErrorMessages.cannotDeleteReferencedRecord,
    super.cause,
  }) : super(code: 'cannot_delete_referenced_record');
}

/// Referenced entity or record was not found.
final class NotFoundFailure extends AppFailure {
  const NotFoundFailure({
    super.message = AppErrorMessages.recordNotFound,
    super.cause,
  }) : super(code: 'not_found');
}

/// Operation already has the maximum of 1 attached document (ADR-004).
final class AttachmentLimitExceededFailure extends AppFailure {
  const AttachmentLimitExceededFailure({
    super.message = AppErrorMessages.attachmentLimitExceeded,
    super.cause,
  }) : super(code: 'attachment_limit_exceeded');
}

/// Failed to store, edit, or read a local document image file.
final class DocumentStorageFailure extends AppFailure {
  const DocumentStorageFailure({
    super.message = AppErrorMessages.documentStorageFailed,
    super.cause,
  }) : super(code: 'document_storage_failed');
}

/// Backup archive failed manifest, checksum, or SQLite integrity checks
/// (ADR-005).
final class CorruptedBackupFailure extends AppFailure {
  const CorruptedBackupFailure({
    super.message = AppErrorMessages.corruptedBackup,
    super.cause,
  }) : super(code: 'corrupted_backup');
}

/// Backup archive schema or format version is incompatible with this app.
final class IncompatibleBackupVersionFailure extends AppFailure {
  const IncompatibleBackupVersionFailure({
    super.message = AppErrorMessages.incompatibleBackupVersion,
    super.cause,
  }) : super(code: 'incompatible_backup_version');
}

/// Database transaction failed and rolled back cleanly with no balance changes
/// (`تعذر حفظ العملية. لم يتم تغيير الأرصدة.`).
final class TransactionAbortedFailure extends AppFailure {
  const TransactionAbortedFailure({
    super.message = AppErrorMessages.transactionAborted,
    super.cause,
  }) : super(code: 'transaction_aborted');
}

/// Fallback failure for unhandled internal errors.
final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure({
    super.message = AppErrorMessages.unexpected,
    super.cause,
  }) : super(code: 'unexpected');
}
