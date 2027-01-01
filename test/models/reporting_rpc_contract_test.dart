import 'package:flutter_test/flutter_test.dart';

import 'package:alqasemysoft/models/ledger_entry.dart';
import 'package:alqasemysoft/models/trial_balance_model.dart';
import 'package:alqasemysoft/services/trial_balance_engine.dart';

void main() {
  group('reporting RPC model contracts', () {
    test('ledger entries accept the SQL running_balance field', () {
      final entry = LedgerEntry.fromJson({
        'date': '2026-12-31',
        'description': 'Posted journal movement',
        'debit': 125.0,
        'credit': 0.0,
        'running_balance': 875.0,
        'is_opening': false,
      });

      expect(entry.balance, 875.0);
      expect(entry.debit, 125.0);
      expect(entry.isOpening, isFalse);
    });

    test('trial balance preserves opening, period and closing RPC totals', () {
      final account = TrialBalanceModel.fromRpcResult({
        'account_id': 'account-1',
        'account_code': '1101',
        'account_name': 'Cash',
        'account_name_ar': 'الصندوق',
        'account_type': 'asset',
        'normal_balance': 'debit',
        'is_parent': false,
        'is_contra': false,
        'opening_debit': 1000.0,
        'opening_credit': 0.0,
        'period_debit': 250.0,
        'period_credit': 100.0,
        'closing_debit': 1150.0,
        'closing_credit': 0.0,
        'closing_balance': 1150.0,
      });

      expect(account.openingBalanceDebit, 1000.0);
      expect(account.periodDebit, 250.0);
      expect(account.periodCredit, 100.0);
      expect(account.closingBalanceDebit, 1150.0);
      expect(account.closingBalanceCredit, 0.0);
      expect(account.signedClosingBalance, 1150.0);
    });

    test('trial balance uses configured normal side with SQL fallback', () {
      expect(
        resolveTrialBalanceNormalBalance(
          accountType: 'asset',
          configuredNormalBalance: 'credit',
        ),
        'credit',
      );
      expect(
        resolveTrialBalanceNormalBalance(
          accountType: 'liability',
          configuredNormalBalance: 'debit',
        ),
        'debit',
      );
      expect(
        resolveTrialBalanceNormalBalance(accountType: 'revenue'),
        'credit',
      );
    });

    test('trial balance closing columns follow signed ledger net', () {
      expect(calculateTrialBalanceClosingSides(400),
          {'debit': 400.0, 'credit': 0.0});
      expect(calculateTrialBalanceClosingSides(-250),
          {'debit': 0.0, 'credit': 250.0});
      expect(calculateTrialBalanceClosingSides(0),
          {'debit': 0.0, 'credit': 0.0});
    });

    test('contra account uses the normal side supplied by the RPC', () {
      final account = TrialBalanceModel.fromRpcResult({
        'account_id': 'account-2',
        'account_code': '1199',
        'account_name': 'Accumulated depreciation',
        'account_type': 'asset',
        'normal_balance': 'credit',
        'is_contra': true,
        'closing_debit': 0.0,
        'closing_credit': 400.0,
        'closing_balance': -400.0,
      });

      expect(account.isContra, isTrue);
      expect(account.isDebitNormal, isFalse);
      expect(account.signedClosingBalance, 400.0);
    });
  });
}
