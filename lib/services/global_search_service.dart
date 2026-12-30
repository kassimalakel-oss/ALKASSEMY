import '../models/product_model.dart';
import '../models/party_model.dart';
import '../models/sales_invoice_model.dart';
import '../models/purchase_model.dart';
import '../models/receipt_voucher_model.dart';
import '../models/payment_voucher_model.dart';
import '../models/journal_entry_model.dart';
import '../services/auth_service.dart';
import '../services/product_service.dart';
import '../services/party_service.dart';
import '../services/sales_service.dart';
import '../services/purchase_service.dart';
import '../services/voucher_service.dart';
import '../services/accounting_service.dart';

enum GlobalSearchKind { product, customer, supplier, salesInvoice, purchase, receiptVoucher, paymentVoucher, journal }

class GlobalSearchResult {
  const GlobalSearchResult({required this.kind, required this.id, required this.title, required this.subtitle, required this.value});
  final GlobalSearchKind kind;
  final String id;
  final String title;
  final String subtitle;
  final Object value;
}

class GlobalSearchService {
  final AuthService authService;
  final ProductService _products = ProductService();
  final PartyService _parties = PartyService();
  final SalesService _sales = SalesService();
  final PurchaseService _purchases = PurchaseService();
  final VoucherService _vouchers = VoucherService();
  final AccountingService _journals = AccountingService();

  GlobalSearchService(this.authService) {
    _products.setAuthService(authService);
    _purchases.setAuthService(authService);
    _vouchers.setAuthService(authService);
  }

  String _norm(String value) => value.trim().toLowerCase();

  bool _matches(String query, Iterable<String?> fields) {
    final q = _norm(query);
    return fields.any((field) => field != null && _norm(field).contains(q));
  }

  Future<List<GlobalSearchResult>> search(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.length < 2) return const [];
    final companyId = await authService.getCurrentCompanyId();
    if (companyId == null || companyId.isEmpty) return const [];
    final branchId = authService.currentBranchId;

    // Each service owns its online/offline retrieval and cache contract.
    // Search never broadens a user's module permissions. A category is
    // queried only when its corresponding view permission is present.
    final data = await Future.wait<Object>([
      authService.hasPermission('products.view')
          ? _products.getProducts(companyId, branchId: branchId)
          : Future.value(<ProductModel>[]),
      authService.hasPermission('customers.view')
          ? _parties.getCustomers(companyId)
          : Future.value(<PartyModel>[]),
      authService.hasPermission('suppliers.view')
          ? _parties.getSuppliers(companyId)
          : Future.value(<PartyModel>[]),
      authService.hasPermission('sales.view')
          ? _sales.getSalesInvoices(companyId, branchId: branchId)
          : Future.value(<SalesInvoiceModel>[]),
      authService.hasPermission('purchases.view')
          ? _purchases.getPurchases(companyId, branchId: branchId)
          : Future.value(<PurchaseModel>[]),
      authService.hasPermission('payments.view')
          ? (branchId == null
              ? _vouchers.getReceiptVouchers(companyId)
              : _vouchers.getReceiptVouchersByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<ReceiptVoucherModel>[]),
      authService.hasPermission('payments.view')
          ? (branchId == null
              ? _vouchers.getPaymentVouchers(companyId)
              : _vouchers.getPaymentVouchersByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<PaymentVoucherModel>[]),
      authService.hasPermission('journals.view')
          ? _journals.getJournalEntries(companyId)
          : Future.value(<JournalEntryModel>[]),
    ]);

    final results = <GlobalSearchResult>[];
    void add(GlobalSearchKind kind, String? id, String title, String subtitle, Object value, Iterable<String?> fields) {
      if (id != null && id.isNotEmpty && _matches(query, fields)) {
        results.add(GlobalSearchResult(kind: kind, id: id, title: title, subtitle: subtitle, value: value));
      }
    }

    for (final p in data[0] as List<ProductModel>) {
      if (p.companyId != companyId || (branchId != null && p.branchId != null && p.branchId!.isNotEmpty && p.branchId != branchId)) continue;
      add(GlobalSearchKind.product, p.id, p.name, ' ${p.code} • ${p.barcode ?? ''}', p, [p.name, p.nameAr, p.code, p.barcode]);
    }
    for (final p in data[1] as List<PartyModel>) {
      if (p.companyId != companyId || !p.isCustomer) continue;
      add(GlobalSearchKind.customer, p.id, p.fullName, p.code, p, [p.fullName, p.code, p.phone, p.mobile, p.email]);
    }
    for (final p in data[2] as List<PartyModel>) {
      if (p.companyId != companyId || !p.isSupplier) continue;
      add(GlobalSearchKind.supplier, p.id, p.fullName, p.code, p, [p.fullName, p.code, p.phone, p.mobile, p.email]);
    }
    for (final x in data[3] as List<SalesInvoiceModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      if (branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.salesInvoice, x.id, x.invoiceNumber, '${x.party?.fullName ?? ''} • ${x.date.toIso8601String().split('T').first}', x, [x.invoiceNumber, x.party?.fullName, x.notes]);
    }
    for (final x in data[4] as List<PurchaseModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      if (branchId != null && x.branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.purchase, x.id, x.purchaseNumber, '${x.party?.fullName ?? ''} • ${x.date.toIso8601String().split('T').first}', x, [x.purchaseNumber, x.party?.fullName, x.notes]);
    }
    for (final x in data[5] as List<ReceiptVoucherModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      if (branchId != null && x.branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.receiptVoucher, x.id, x.voucherNumber, '${x.partyName ?? x.party?.fullName ?? ''} • ${x.amount}', x, [x.voucherNumber, x.partyName, x.party?.fullName, x.referenceNumber, x.notes]);
    }
    for (final x in data[6] as List<PaymentVoucherModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      if (branchId != null && x.branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.paymentVoucher, x.id, x.voucherNumber, '${x.partyName ?? x.party?.fullName ?? ''} • ${x.amount}', x, [x.voucherNumber, x.partyName, x.party?.fullName, x.referenceNumber, x.notes]);
    }
    for (final x in data[7] as List<JournalEntryModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      if (branchId != null && x.branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.journal, x.id, 'قيد #${x.entryNumber ?? ''}', x.description, x, [x.entryNumber?.toString(), x.description, x.reference]);
    }
    return results;
  }
}
