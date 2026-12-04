/// Feature-specific Arabic validation messages for Cashbox operations.
abstract final class CashboxValidationMessages {
  static const String emptyExpenseDescription = 'أدخل وصف المصروف.';
  static const String invalidSaleId = 'معرّف الفاتورة غير صالح.';
  static const String invalidUserId = 'معرّف المستخدم غير صالح.';
  static const String invalidTransactionId = 'معرّف الحركة غير صالح.';
  static const String cannotReverseCorrection = 'لا يمكن عكس حركة تصحيح.';
  static const String cannotReverseDraft = 'لا يمكن عكس حركة غير معتمدة.';
  static const String cannotReverseZeroOpening =
      'لا يمكن عكس رصيد افتتاحي قيمته صفر.';
  static const String duplicateSaleCashEntry =
      'تم تسجيل حركة الخزنة لهذه الفاتورة مسبقاً.';
  static const String invalidPagination =
      'قيم الترقيم (الحد والإزاحة) يجب أن تكون أكبر من أو تساوي صفر.';
}
