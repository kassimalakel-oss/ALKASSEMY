// Parity fixtures mirror the reporting RPC's period, contra, and cash-flow rules.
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

    test('trial balance normal side follows account type and contra metadata like the RPC', () {
      expect(resolveTrialBalanceNormalBalance(accountType: 'asset'), 'debit');
      expect(resolveTrialBalanceNormalBalance(accountType: 'liability'), 'credit');
      expect(resolveTrialBalanceNormalBalance(accountType: 'asset', isContra: true), 'credit');
      expect(resolveTrialBalanceNormalBalance(accountType: 'revenue', isContra: true), 'debit');
    });

    test('trial balance current-period movements match RPC scope and prior periods remain opening', () {
      expect(isReportingPeriodMovement(null, 'period-current'), isTrue);
      expect(isReportingPeriodMovement('period-current', 'period-current'), isTrue);
      expect(isReportingPeriodMovement('period-previous', 'period-current'), isFalse);
    });

    test('balance sheet contra amount follows the RPC signed normal-side formula', () {
      expect(calculateBalanceSheetAccountAmount(normalBalance: 'credit', debitBalance: 0, creditBalance: 400, isContra: true), -400);
      expect(calculateBalanceSheetAccountAmount(normalBalance: 'debit', debitBalance: 900, creditBalance: 100, isContra: false), 800);
    });

    test('cash flow allocation matches RPC counterpart weights and categories', () {
      final allocation = allocateCashFlowByCounterpart(cashDelta: 200, counterparts: const [
        CashFlowCounterpartLine(accountId: 'inventory', accountCode: '1501', accountName: 'Inventory', accountType: 'asset', debitBase: 60, creditBase: 0),
        CashFlowCounterpartLine(accountId: 'loan', accountCode: '2501', accountName: 'Loan payable', accountType: 'liability', debitBase: 0, creditBase: 40),
        CashFlowCounterpartLine(accountId: 'revenue', accountCode: '4101', accountName: 'Revenue', accountType: 'revenue', debitBase: 0, creditBase: 100),
      ]);
      expect(allocation.investing, 60);
      expect(allocation.financing, 40);
      expect(allocation.operating, 100);
      expect(allocation.net, 200);
      expect(allocation.lines.map((line) => line.category), ['investing', 'financing', 'operating']);
    });

    test('cash flow allocation handles negative movement and rejects unclassified entries', () {
      final allocation = allocateCashFlowByCounterpart(cashDelta: -50, counterparts: const [
        CashFlowCounterpartLine(accountId: 'expense', accountCode: '5101', accountName: 'Expense', accountType: 'expense', debitBase: 50, creditBase: 0),
      ]);
      expect(allocation.operating, -50);
      expect(() => allocateCashFlowByCounterpart(cashDelta: 25, counterparts: const []), throwsStateError);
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
