/// Currency conversion convention used by invoices and inventory:
/// exchangeRate = transaction-currency units per one company-base-currency unit.
/// Therefore base -> transaction multiplies, transaction -> base divides.
class ExchangeRateMath {
  const ExchangeRateMath._();

  static double toTransaction(double baseAmount, double exchangeRate) {
    _validate(baseAmount, exchangeRate);
    return baseAmount * exchangeRate;
  }

  static double toBase(double transactionAmount, double exchangeRate) {
    _validate(transactionAmount, exchangeRate);
    return transactionAmount / exchangeRate;
  }

  static void _validate(double amount, double exchangeRate) {
    if (!amount.isFinite || !exchangeRate.isFinite || exchangeRate <= 0) {
      throw ArgumentError(
        'المبلغ وسعر الصرف يجب أن يكونا قيمتين رقميتين صالحتين، وسعر الصرف موجباً.',
      );
    }
  }
}
