import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/sales_invoice_item_model.dart';
import 'package:alqasemysoft/models/sales_invoice_model.dart';
import 'package:alqasemysoft/models/product_model.dart';
import 'package:alqasemysoft/utils/exchange_rate_math.dart';

void main() {
  group('sales invoice currency and cost snapshots', () {
    test('currency symbols resolve independently without eager translations', () {
      expect(SalesInvoiceModel.getCurrencySymbol('USD'), r'$');
      expect(SalesInvoiceModel.getCurrencySymbol('EUR'), '€');
      expect(SalesInvoiceModel.getCurrencySymbol('GBP'), '£');
      expect(SalesInvoiceModel.getCurrencySymbol('YER'), '﷼');
      expect(SalesInvoiceModel.getCurrencySymbol('UNKNOWN'), 'UNKNOWN');
    });

    test('converts transaction amount using the saved base-to-transaction rate', () {
      final now = DateTime.utc(2026, 12, 23);
      final invoice = SalesInvoiceModel(
        invoiceNumber: 'INV-TEST',
        date: now,
        totalAmount: 53000,
        paidAmount: 10600,
        remainingAmount: 42400,
        currency: 'YER',
        exchangeRate: 530,
        baseCurrencyCode: 'USD',
        createdAt: now,
        updatedAt: now,
      );

      expect(invoice.baseAmount, 100);
      expect(invoice.basePaidAmount, 20);
      expect(invoice.baseRemainingAmount, 80);
      expect(invoice.isBaseCurrency, isFalse);
      expect(invoice.formattedBaseAmount, contains(r'$'));
    });

    test('recognizes the configured base currency instead of hard-coded YER', () {
      final now = DateTime.utc(2026, 12, 23);
      final invoice = SalesInvoiceModel(
        invoiceNumber: 'INV-BASE',
        date: now,
        totalAmount: 100,
        currency: 'USD',
        exchangeRate: 1,
        baseCurrencyCode: 'USD',
        createdAt: now,
        updatedAt: now,
      );
      expect(invoice.isBaseCurrency, isTrue);
      expect(invoice.baseAmount, 100);
    });

    test('round-trips the product master purchase price currency', () {
      final now = DateTime.utc(2026, 12, 23);
      final product = ProductModel(
        code: 'P-1',
        name: 'Test',
        purchasePrice: 12.5,
        purchasePriceCurrencyCode: 'USD',
        companyId: 'company',
        createdAt: now,
        updatedAt: now,
      );
      final restored = ProductModel.fromJson({
        ...product.toJson(),
        'company_id': 'company',
        'created_at': now.toIso8601String(),
      });
      expect(restored.purchasePriceCurrencyCode, 'USD');
    });

    test('exchange-rate convention is transaction units per base unit', () {
      expect(ExchangeRateMath.toTransaction(100, 530), 53000);
      expect(ExchangeRateMath.toBase(53000, 530), 100);
      expect(() => ExchangeRateMath.toBase(10, 0), throwsArgumentError);
    });

    test('round-trips historical unit cost and its currency', () {
      final now = DateTime.utc(2026, 12, 23);
      final item = SalesInvoiceItemModel(
        invoiceId: 'invoice-id',
        productId: 'product-id',
        productName: 'Test item',
        quantity: 3,
        unitPrice: 20,
        costPerUnitBase: 7.25,
        costCurrencyCode: 'USD',
        createdAt: now,
      );

      final restored = SalesInvoiceItemModel.fromJson({
        ...item.toJson(),
        'created_at': now.toIso8601String(),
      });

      expect(restored.costPerUnitBase, 7.25);
      expect(restored.costCurrencyCode, 'USD');
      expect(restored.quantity * restored.costPerUnitBase!, 21.75);
    });
  });
}