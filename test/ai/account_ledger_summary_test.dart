import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/ledger_entry.dart';

LedgerEntry _entry({
  bool isOpening = false,
  required double debit,
  required double credit,
  required double balance,
}) {
  return LedgerEntry(
    isOpening: isOpening,
    date: DateTime(2026, 12, 1),
    description: isOpening ? 'الرصيد الافتتاحي' : 'حركة',
    debit: debit,
    credit: credit,
    balance: balance,
  );
}

void main() {
  group('AI account ledger summary', () {
    test('uses explicit opening row and excludes it from period movements', () {
      final ledger = <LedgerEntry>[
        _entry(isOpening: true, debit: 125, credit: 0, balance: 125),
        _entry(debit: 40, credit: 0, balance: 165),
        _entry(debit: 0, credit: 15, balance: 150),
      ];

      expect(ledger.openingBalance, 125);
      expect(ledger.periodEntries, hasLength(2));
      expect(
        ledger.periodEntries.fold<double>(
          0,
          (sum, entry) => sum + entry.debit,
        ),
        40,
      );
      expect(ledger.last.balance, 150);
    });

    test('derives opening balance when RPC omits a zero opening row', () {
      final ledger = <LedgerEntry>[
        _entry(debit: 40, credit: 0, balance: 40),
        _entry(debit: 0, credit: 15, balance: 25),
      ];

      expect(ledger.openingBalance, 0);
      expect(ledger.periodEntries, hasLength(2));
      expect(ledger.last.balance, 25);
    });
  });
}
