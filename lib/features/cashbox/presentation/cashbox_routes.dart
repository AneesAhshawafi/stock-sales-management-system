/// Route paths and names for the `cashbox` feature (ready to mount in
/// `lib/core/router/app_router.dart`).
abstract final class CashboxRoutes {
  static const String cashbox = '/cashbox';
  static const String opening = '/cashbox/opening';
  static const String newExpense = '/cashbox/expense/new';
  static const String newBankDeposit = '/cashbox/deposit/new';

  static const String cashboxName = 'cashbox';
  static const String openingName = 'cashbox-opening';
  static const String newExpenseName = 'cashbox-expense-new';
  static const String newBankDepositName = 'cashbox-deposit-new';
}
