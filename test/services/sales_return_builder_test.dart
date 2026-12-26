import 'package:flutter_test/flutter_test.dart';

import 'package:alqasemysoft/services/builders/sales_return_builder.dart';

void main() {
  group('SalesReturnBuilder', () {
    const accounts = <String, String>{
      'sales_returns': 'sales-returns',
      'tax': 'tax-payable',
      'customer': 'customer',
      'cash': 'cash',
    };

    test('keeps the journal balanced when a return includes a discount', () {
      final lines = SalesReturnBuilder.build(
        companyId: 'company-1',
        totalAmount: 120,
        taxAmount: 10,
        discountAmount: 20,
        returnNumber: 'SR-1',
        accountIds: accounts,
        isCash: true,
        cashBoxId: 'cash-box-1',
      );

      final debit = lines.fold<double>(0, (sum, line) => sum + line.debit);
      final credit = lines.fold<double>(0, (sum, line) => sum + line.credit);

      expect(debit, 100);
      expect(credit, 100);
      expect(lines.firstWhere((line) => line.accountId == 'sales-returns').debit, 90);
      expect(lines.firstWhere((line) => line.accountId == 'tax-payable').debit, 10);
      expect(lines.last.credit, 100);
      expect(lines.last.cashBoxId, 'cash-box-1');
    });

    test('keeps the journal balanced when there is no discount', () {
      final lines = SalesReturnBuilder.build(
        companyId: 'company-1',
        totalAmount: 110,
        taxAmount: 10,
        discountAmount: 0,
        returnNumber: 'SR-2',
        accountIds: accounts,
        isCash: true,
        cashBoxId: 'cash-box-1',
      );

      final debit = lines.fold<double>(0, (sum, line) => sum + line.debit);
      final credit = lines.fold<double>(0, (sum, line) => sum + line.credit);

      expect(debit, 110);
      expect(credit, 110);
    });

    test('rejects a discount larger than the amount before tax', () {
      expect(
        () => SalesReturnBuilder.build(
          companyId: 'company-1',
          totalAmount: 110,
          taxAmount: 10,
          discountAmount: 101,
          returnNumber: 'SR-3',
          accountIds: accounts,
          isCash: true,
        ),
        throwsArgumentError,
      );
    });
  });
}
