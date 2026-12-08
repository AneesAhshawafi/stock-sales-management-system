/// Route paths and names for the `cashbox` feature.
abstract final class CashboxRoutes {
  static const String cashbox = '/cashbox';
  static const String opening = '/cashbox/opening';
  static const String newExpense = '/cashbox/expense/new';
  static const String newBankDeposit = '/cashbox/deposit/new';
  static const String transactionDetailsPattern = '/cashbox/transactions/:id';

  static String transactionDetailsLocation(int transactionId) =>
      '/cashbox/transactions/$transactionId';

  static String openingEditLocation(int transactionId) =>
      '$opening?editId=$transactionId';

  static String expenseEditLocation(int transactionId) =>
      '$newExpense?editId=$transactionId';

  static String bankDepositEditLocation(int transactionId) =>
      '$newBankDeposit?editId=$transactionId';

  static const String cashboxName = 'cashbox';
  static const String openingName = 'cashbox-opening';
  static const String newExpenseName = 'cashbox-expense-new';
  static const String newBankDepositName = 'cashbox-deposit-new';
  static const String transactionDetailsName = 'cashbox-transaction-details';
}
