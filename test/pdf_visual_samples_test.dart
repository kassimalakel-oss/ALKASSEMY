import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show Locale;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:pdf/widgets.dart' as pw;
import 'package:alqasemysoft/models/financial_report_model.dart';
import 'package:alqasemysoft/models/payment_model.dart';
import 'package:alqasemysoft/models/product_model.dart';
import 'package:alqasemysoft/models/sales_invoice_model.dart';
import 'package:alqasemysoft/models/sales_invoice_item_model.dart';
import 'package:alqasemysoft/models/purchase_model.dart';
import 'package:alqasemysoft/models/purchase_item_model.dart';
import 'package:alqasemysoft/providers/settings_provider.dart';
import 'package:alqasemysoft/services/pdf/balance_sheet_pdf_generator.dart';
import 'package:alqasemysoft/services/pdf/base_pdf_generator.dart';
import 'package:alqasemysoft/services/pdf/party_statement_pdf_generator.dart';
import 'package:alqasemysoft/services/pdf/payment_pdf_generator.dart';
import 'package:alqasemysoft/services/pdf/invoice_pdf_generator.dart';
import 'package:alqasemysoft/services/pdf/warehouse_report_pdf_generator.dart';

const _company = <String, dynamic>{
  'name': 'شركة القاسمي للتجارة - بيانات تجريبية',
  'tax_number': 'TEST-TAX-2026',
  'phone': '01 234 567',
  'email': 'demo@example.test',
  'address': 'صنعاء - الجمهورية اليمنية',
};
const _branch = <String, dynamic>{'name': 'الفرع الرئيسي - تجريبي'};
const _user = <String, dynamic>{'full_name': 'مسؤول النظام التجريبي'};

class _PreviewSettingsProvider extends ChangeNotifier implements SettingsProvider {
  @override
  String get currencyCode => 'YER';
  @override
  String get currencySymbol => '﷼';
  @override
  String get displayCurrencyCode => 'YER';
  @override
  bool get hasSettings => false;
  @override
  double convertToDisplayCurrency(double amount) => amount;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PaymentPreviewGenerator extends PaymentPdfGenerator {
  @override
  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async => null;
}

class _InvoicePreviewGenerator extends InvoicePdfGenerator {
  @override
  Future<Map<String, dynamic>> fetchCompanyData() async => _company;
  @override
  Future<Map<String, dynamic>?> fetchBranchData() async => _branch;
  @override
  Future<Map<String, dynamic>?> fetchUserData() async => _user;
  @override
  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async => null;
}

class _PartyPreviewGenerator extends PartyStatementPdfGenerator {
  @override
  Future<Map<String, dynamic>> fetchCompanyData() async => _company;
  @override
  Future<Map<String, dynamic>?> fetchBranchData() async => _branch;
  @override
  Future<Map<String, dynamic>?> fetchUserData() async => _user;
  @override
  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async => null;
}
class _BalancePreviewGenerator extends BalanceSheetPdfGenerator {
  @override
  Future<Map<String, dynamic>> fetchCompanyData() async => _company;
  @override
  Future<Map<String, dynamic>?> fetchBranchData() async => _branch;
  @override
  Future<Map<String, dynamic>?> fetchUserData() async => _user;
  @override
  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async => null;
}
class _WarehousePreviewGenerator extends WarehouseReportPdfGenerator {
  @override
  Map<String, dynamic> getCompanyDataFromSettings(SettingsProvider provider) => _company;
  @override
  Future<Map<String, dynamic>?> fetchBranchData() async => _branch;
  @override
  Future<Map<String, dynamic>?> fetchUserData() async => _user;
  @override
  Future<pw.MemoryImage?> loadCompanyLogo({bool forceRefresh = false}) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('generate four Arabic PDF files for manual visual inspection', () async {
    final translationData = jsonDecode(
      await File('assets/translations/ar.json').readAsString(),
    ) as Map<String, dynamic>;
    Localization.load(
      const Locale('ar'),
      translations: Translations(translationData),
    );
    BasePdfGenerator.setPdfLocale('ar');
    await BasePdfGenerator.loadArabicFonts();
    final output = Directory('build/pdf-preview');
    if (output.existsSync()) output.deleteSync(recursive: true);
    output.createSync(recursive: true);
    final settings = _PreviewSettingsProvider();
    final now = DateTime(2026, 12, 30);

    final paymentBytes = await _PaymentPreviewGenerator().generatePaymentVoucher(
      payment: PaymentModel(
        paymentNumber: 'RCV-TEST-2026-001',
        paymentDate: now,
        paymentType: PaymentModel.typeReceipt,
        amount: 125000,
        paymentMethod: PaymentModel.methodCash,
        referenceNumber: 'REF-AR-001',
        notes: 'دفعة تجريبية لاختبار اتجاه النصوص العربية ومحاذاة المبالغ.',
        createdAt: now,
        currencyCode: 'YER',
      ),
      settingsProvider: settings,
      companyData: _company,
      branchData: _branch,
      userData: _user,
    );
    _writePdf(output, '01-payment-voucher-ar.pdf', paymentBytes);

    // Invoice previews include selected packaging quantities and prices.
    // Three cartons × 24 base units must display as 3 cartons (72 pieces).
    final baseProduct = ProductModel(
      code: 'UOM-TEST-001',
      name: 'منتج تجريبي - عبوة كرتون',
      unit: 'قطعة',
      companyId: 'demo-company',
      createdAt: now,
      updatedAt: now,
    );
    final salesInvoice = SalesInvoiceModel(
      invoiceNumber: 'INV-UOM-TEST-001',
      date: now,
      subtotal: 360,
      totalAmount: 360,
      currency: 'YER',
      createdAt: now,
      updatedAt: now,
    );
    final salesInvoiceItems = [
      SalesInvoiceItemModel(
        invoiceId: 'invoice-uom-test',
        productId: 'product-uom-test',
        productName: 'منتج تجريبي - عبوة كرتون',
        product: baseProduct,
        quantity: 72,
        unitPrice: 5,
        total: 360,
        selectedUnitId: 'uom-carton-24',
        selectedUnitName: 'كرتون',
        selectedQuantity: 3,
        unitFactorToBase: 24,
        expiryDate: now.add(const Duration(days: 10)),
        createdAt: now,
      ),
    ];
    final salesInvoiceBytes = await _InvoicePreviewGenerator().generateSalesInvoice(
      invoice: salesInvoice,
      items: salesInvoiceItems,
      settingsProvider: settings,
    );
    _writePdf(output, '02-sales-invoice-uom-ar.pdf', salesInvoiceBytes);

    final purchase = PurchaseModel(
      purchaseNumber: 'PUR-UOM-TEST-001',
      date: now,
      subtotal: 360,
      totalAmount: 360,
      currency: 'YER',
      createdAt: now,
      updatedAt: now,
    );
    final purchaseItems = [
      PurchaseItemModel(
        purchaseId: 'purchase-uom-test',
        productId: 'product-uom-test',
        productName: 'منتج تجريبي - عبوة كرتون',
        product: baseProduct,
        quantity: 72,
        unitPrice: 5,
        total: 360,
        selectedUnitId: 'uom-carton-24',
        selectedUnitName: 'كرتون',
        selectedQuantity: 3,
        unitFactorToBase: 24,
        expiryDate: now.add(const Duration(days: 10)),
        createdAt: now,
      ),
    ];
    final purchaseBytes = await _InvoicePreviewGenerator().generatePurchaseInvoice(
      purchase: purchase,
      items: purchaseItems,
      settingsProvider: settings,
    );
    _writePdf(output, '03-purchase-invoice-uom-ar.pdf', purchaseBytes);

    final partyBytes = await _PartyPreviewGenerator().generatePartyStatement(
      statement: {
        'party': {
          'name': 'مؤسسة النور للتوريدات',
          'code': 'CUS-TEST-014',
          'phone': '777 123 456',
          'email': 'customer@example.test',
          'current_balance': 87500.0,
        },
        'party_roles': ['customer'],
        'summary': {
          'total_sales': 250000.0,
          'total_paid': 162500.0,
          'total_remaining': 87500.0,
        },
        'transactions': [
          {
            'date': now, 'type_name': 'فاتورة مبيعات', 'type': 'sale',
            'reference': 'INV-TEST-001',
            'description': 'توريد مواد غذائية - اختبار طباعة',
            'debit': 250000.0, 'credit': 0.0, 'balance': 250000.0,
          },
          {
            'date': now, 'type_name': 'سند قبض', 'type': 'receipt',
            'reference': 'RCV-TEST-001',
            'description': 'دفعة نقدية تجريبية',
            'debit': 0.0, 'credit': 162500.0, 'balance': 87500.0,
          },
        ],
      },
      settingsProvider: settings,
    );
    _writePdf(output, '04-party-statement-ar.pdf', partyBytes);

    final assets = FinancialReportRaw(
      companyId: 'demo-company', companyName: _company['name'] as String,
      companyCurrency: 'YER', accountId: 'demo-cash', accountCode: '1101',
      accountName: 'الصندوق الرئيسي', accountType: 'asset',
      balanceDate: '2026-12-30', openingDebit: 100000, openingCredit: 0,
      periodDebit: 50000, periodCredit: 25000, closingDebit: 125000,
      closingCredit: 0, netClosingBalance: 125000,
    );
    final liabilities = FinancialReportRaw(
      companyId: 'demo-company', companyName: _company['name'] as String,
      companyCurrency: 'YER', accountId: 'demo-payables', accountCode: '2101',
      accountName: 'الموردون', accountType: 'liability',
      balanceDate: '2026-12-30', openingDebit: 0, openingCredit: 20000,
      periodDebit: 5000, periodCredit: 7500, closingDebit: 0,
      closingCredit: 22500, netClosingBalance: -22500,
    );
    final equity = FinancialReportRaw(
      companyId: 'demo-company', companyName: _company['name'] as String,
      companyCurrency: 'YER', accountId: 'demo-equity', accountCode: '3101',
      accountName: 'رأس المال', accountType: 'equity',
      balanceDate: '2026-12-30', openingDebit: 0, openingCredit: 102500,
      periodDebit: 0, periodCredit: 0, closingDebit: 0,
      closingCredit: 102500, netClosingBalance: -102500,
    );
    final balanceBytes = await _BalancePreviewGenerator().generateBalanceSheet(
      balanceSheet: BalanceSheet(
        currentAssets: [assets], fixedAssets: const [],
        currentLiabilities: [liabilities], longTermLiabilities: const [],
        equity: [equity], totalAssets: 125000, totalLiabilities: 22500,
        totalEquity: 102500, asOfDate: now, companyCurrency: 'YER',
      ),
      asOfDate: now,
    );
    _writePdf(output, '05-balance-sheet-ar.pdf', balanceBytes);

    final warehouseBytes = await _WarehousePreviewGenerator().generateWarehouseInventoryReport(
      warehouseData: [
        {
          'product_name': 'نوتيلا جالون 3 كجم',
          'warehouse_name': 'المخزن الرئيسي',
          'quantity': 30.0, 'product_unit': 'حبة',
          'purchase_price': 18000.0, 'total_cost': 540000.0,
          'total_sales_value': 660000.0, 'expected_profit': 120000.0,
          'stock_status': 'in_stock',
        },
        {
          'product_name': 'زيت نباتي 1 لتر',
          'warehouse_name': 'المخزن الرئيسي',
          'quantity': 48.0, 'product_unit': 'كرتون',
          'purchase_price': 12000.0, 'total_cost': 576000.0,
          'total_sales_value': 672000.0, 'expected_profit': 96000.0,
          'stock_status': 'in_stock',
        },
      ],
      summary: {
        'total_cost': 1116000.0,
        'total_sales_value': 1332000.0,
        'total_expected_profit': 216000.0,
      },
      settingsProvider: settings,
      warehouseName: 'المخزن الرئيسي - بيانات تجريبية',
      groupProducts: false,
      currencyCode: 'YER',
    );
    _writePdf(output, '06-warehouse-inventory-ar.pdf', warehouseBytes);

    final files = output.listSync().whereType<File>()
      .where((file) => file.path.toLowerCase().endsWith('.pdf')).toList();
    expect(files, hasLength(6));
    for (final file in files) {
      final bytes = file.readAsBytesSync();
      expect(bytes.length, greaterThan(1000), reason: file.path);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-', reason: file.path);
    }
  });
}

void _writePdf(Directory directory, String name, List<int> bytes) {
  File('${directory.path}/$name').writeAsBytesSync(bytes, flush: true);
}
