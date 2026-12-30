import '../models/product_model.dart';
import '../models/party_model.dart';
import '../models/sales_invoice_model.dart';
import '../models/purchase_model.dart';
import '../models/receipt_voucher_model.dart';
import '../models/payment_voucher_model.dart';
import '../models/journal_entry_model.dart';
import '../models/employee_model.dart';
import '../models/sales_return_model.dart';
import '../models/purchase_return_model.dart';
import '../models/account_model.dart';
import '../models/cash_box_model.dart';
import '../models/cost_center_model.dart';
import '../models/stock_movement_model.dart';
import '../models/warehouse_model.dart';
import '../services/auth_service.dart';
import '../services/product_service.dart';
import '../services/party_service.dart';
import '../services/sales_service.dart';
import '../services/purchase_service.dart';
import '../services/voucher_service.dart';
import '../services/accounting_service.dart';
import '../services/employee_service.dart';
import '../services/sales_return_service.dart';
import '../services/purchase_return_service.dart';
import '../services/cost_center_service.dart';
import '../services/cash_box_service.dart';
import '../services/stock_movement_service.dart';
import '../services/warehouse_service.dart';

enum GlobalSearchKind { product, customer, supplier, employee, account, cashBox, costCenter, warehouse, stockMovement, salesReturn, purchaseReturn, salesInvoice, purchase, receiptVoucher, paymentVoucher, journal, report }

class GlobalSearchResult {
  const GlobalSearchResult({required this.kind, required this.id, required this.title, required this.subtitle, required this.value, this.routeKey});
  final GlobalSearchKind kind;
  final String id;
  final String title;
  final String subtitle;
  final Object value;
  final String? routeKey;
}

/// Shared query normalization used by every searchable module.
class GlobalSearchText {
  static String normalize(String value) {
    var text = value.toLowerCase().trim();
    text = text.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '');
    text = text.replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي').replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي').replaceAll('ة', 'ه')
        .replaceAll('ـ', '');
    const digits = {'٠':'0','١':'1','٢':'2','٣':'3','٤':'4','٥':'5','٦':'6','٧':'7','٨':'8','٩':'9','۰':'0','۱':'1','۲':'2','۳':'3','۴':'4','۵':'5','۶':'6','۷':'7','۸':'8','۹':'9'};
    digits.forEach((from, to) { text = text.replaceAll(from, to); });
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }

  static bool matches(String query, Iterable<String?> fields) {
    final normalizedQuery = normalize(query);
    final tokens = normalizedQuery.split(' ').where((part) => part.isNotEmpty);
    if (tokens.isEmpty) return false;
    final searchable = fields.whereType<String>().map(normalize).join(' ');
    return tokens.every(searchable.contains);
  }
}

class GlobalSearchScope {
  static bool allows({
    required String companyId,
    required String? recordCompanyId,
    required String? selectedBranchId,
    required String? recordBranchId,
  }) {
    if (recordCompanyId != companyId) return false;
    return selectedBranchId == null || recordBranchId == selectedBranchId;
  }
}

class GlobalSearchService {
  final AuthService authService;
  final ProductService _products = ProductService();
  final PartyService _parties = PartyService();
  final SalesService _sales = SalesService();
  final PurchaseService _purchases = PurchaseService();
  final VoucherService _vouchers = VoucherService();
  final AccountingService _journals = AccountingService();
  final EmployeeService _employees = EmployeeService();
  final SalesReturnService _salesReturns = SalesReturnService();
  final PurchaseReturnService _purchaseReturns = PurchaseReturnService();
  final CostCenterService _costCenters = CostCenterService();
  final CashBoxService _cashBoxes = CashBoxService();
  final StockMovementService _stockMovements = StockMovementService();
  final WarehouseService _warehouses = WarehouseService();
  List<Object>? _cachedData;
  String? _cachedDataScope;
  DateTime? _cachedDataAt;

  GlobalSearchService(this.authService) {
    _products.setAuthService(authService);
    _purchases.setAuthService(authService);
    _vouchers.setAuthService(authService);
  }

  bool _matches(String query, Iterable<String?> fields) =>
      GlobalSearchText.matches(query, fields);

  Future<List<GlobalSearchResult>> search(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.length < 2) return const [];
    final companyId = await authService.getCurrentCompanyId();
    if (companyId == null || companyId.isEmpty) return const [];
    final branchId = authService.currentBranchId;

    // Each service owns its online/offline retrieval and cache contract.
    // Search never broadens a user's module permissions. A category is
    // queried only when its corresponding view permission is present.
    final permissionFingerprint = (authService.userPermissions ?? const <String>[]).toList()..sort();
    final scopeKey = '${authService.currentUserId ?? ''}|$companyId|${branchId ?? ''}|${permissionFingerprint.join(',')}';
    final cachedAt = _cachedDataAt;
    late final List<Object> data;
    if (_cachedData != null && _cachedDataScope == scopeKey && cachedAt != null &&
        DateTime.now().difference(cachedAt) < const Duration(seconds: 15)) {
      data = _cachedData!;
    } else {
      data = await Future.wait<Object>([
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
      authService.hasPermission('receipt_vouchers.view')
          ? (branchId == null
              ? _vouchers.getReceiptVouchers(companyId)
              : _vouchers.getReceiptVouchersByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<ReceiptVoucherModel>[]),
      authService.hasPermission('payment_vouchers.view')
          ? (branchId == null
              ? _vouchers.getPaymentVouchers(companyId)
              : _vouchers.getPaymentVouchersByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<PaymentVoucherModel>[]),
      authService.hasPermission('journals.view')
          ? _journals.getJournalEntries(companyId)
          : Future.value(<JournalEntryModel>[]),
      authService.hasPermission('employees.view')
          ? _employees.getEmployees(companyId, activeOnly: false)
          : Future.value(<EmployeeModel>[]),
      authService.hasPermission('accounts.view')
          ? _journals.getAccounts(companyId)
          : Future.value(<AccountModel>[]),
      authService.hasPermission('cash_boxes.view')
          ? _cashBoxes.getCashBoxes(companyId, branchId: branchId)
          : Future.value(<CashBoxModel>[]),
      authService.hasPermission('cost_centers.view')
          ? _costCenters.getCostCenters(companyId, branchId: branchId)
          : Future.value(<CostCenterModel>[]),
      authService.hasPermission('warehouses.view')
          ? _warehouses.getWarehouses(companyId)
          : Future.value(<WarehouseModel>[]),
      authService.hasPermission('stock_movements.view')
          ? _stockMovements.getStockMovements(companyId, page: 0, pageSize: 100, branchId: branchId)
          : Future.value(<StockMovementModel>[]),
      authService.hasPermission('sales_returns.view')
          ? (branchId == null ? _salesReturns.getSalesReturns(companyId) : _salesReturns.getSalesReturnsByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<SalesReturnModel>[]),
      authService.hasPermission('purchase_returns.view')
          ? (branchId == null ? _purchaseReturns.getPurchaseReturns(companyId) : _purchaseReturns.getPurchaseReturnsByBranch(companyId: companyId, branchId: branchId))
          : Future.value(<PurchaseReturnModel>[]),
      ]);
      _cachedData = data;
      _cachedDataScope = scopeKey;
      _cachedDataAt = DateTime.now();
    }

    final results = <GlobalSearchResult>[];
    // Reports are discoverable by name and common Arabic/English aliases.
    const reports = <({String key, String title, String description, List<String> terms})>[
      (key:'trial_balance',title:'ميزان المراجعة',description:'الأرصدة المدينة والدائنة',terms:['trial balance','ميزان','مراجعة']),
      (key:'general_ledger',title:'دفتر الأستاذ العام',description:'حركة الحسابات ودفتر الأستاذ',terms:['general ledger','دفتر الاستاذ','ledger']),
      (key:'account_statement',title:'كشف حساب',description:'كشف حساب الحسابات',terms:['account statement','كشف الحساب']),
      (key:'balance_sheet',title:'الميزانية العمومية',description:'الأصول والالتزامات وحقوق الملكية',terms:['balance sheet','الميزانيه']),
      (key:'income_statement',title:'قائمة الدخل',description:'الإيرادات والمصروفات وصافي الربح',terms:['income statement','الارباح والخسائر']),
      (key:'cash_flow',title:'التدفقات النقدية',description:'حركة التدفقات النقدية',terms:['cash flow','التدفق النقدي']),
      (key:'retained_earnings',title:'الأرباح المحتجزة',description:'تقرير الأرباح المحتجزة',terms:['retained earnings']),
      (key:'sales_report',title:'تقرير المبيعات',description:'تحليل فواتير المبيعات',terms:['sales report','المبيعات']),
      (key:'purchase_report',title:'تقرير المشتريات',description:'تحليل فواتير المشتريات',terms:['purchase report','المشتريات']),
      (key:'sales_returns',title:'تقرير مرتجعات المبيعات',description:'حركة مرتجعات المبيعات',terms:['sales returns','مردودات المبيعات']),
      (key:'party_statements',title:'كشوف حسابات الأطراف',description:'كشوف العملاء والموردين',terms:['party statements','كشوف الاطراف','كشف عميل','كشف مورد']),
      (key:'warehouse_inventory',title:'جرد المخازن',description:'أرصدة الأصناف حسب المخزن',terms:['warehouse inventory','جرد المخزن','رصيد المخزون']),
      (key:'stock_card',title:'بطاقة حركة الصنف',description:'تفاصيل حركة الصنف بالمخزن',terms:['stock card','بطاقة المخزون','حركة صنف']),
      (key:'warehouse_valuation',title:'تقييم المخزون',description:'القيمة المالية للمخزون',terms:['warehouse valuation','قيمة المخزون']),
    ];
    if (authService.hasPermission('reports.view')) {
      for (final report in reports) {
        if (_matches(query, [report.title, report.description, ...report.terms])) {
          results.add(GlobalSearchResult(kind: GlobalSearchKind.report, id: report.key,
            title: report.title, subtitle: report.description, value: report.key, routeKey: report.key));
        }
      }
    }
    void add(GlobalSearchKind kind, String? id, String title, String subtitle, Object value, Iterable<String?> fields) {
      if (id != null && id.isNotEmpty && _matches(query, fields)) {
        results.add(GlobalSearchResult(kind: kind, id: id, title: title, subtitle: subtitle, value: value));
      }
    }

    for (final p in data[0] as List<ProductModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: p.companyId, selectedBranchId: null, recordBranchId: null)) continue;
      add(GlobalSearchKind.product, p.id, p.name, ' ${p.code} • ${p.barcode ?? ''}', p, [p.name, p.nameAr, p.code, p.barcode]);
    }
    for (final p in data[1] as List<PartyModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: p.companyId, selectedBranchId: null, recordBranchId: null) || !p.isCustomer) continue;
      add(GlobalSearchKind.customer, p.id, p.fullName, p.code, p, [p.fullName, p.code, p.phone, p.mobile, p.email]);
    }
    for (final p in data[2] as List<PartyModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: p.companyId, selectedBranchId: null, recordBranchId: null) || !p.isSupplier) continue;
      add(GlobalSearchKind.supplier, p.id, p.fullName, p.code, p, [p.fullName, p.code, p.phone, p.mobile, p.email]);
    }
    for (final x in data[3] as List<SalesInvoiceModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.salesInvoice, x.id, x.invoiceNumber, '${x.party?.fullName ?? ''} • ${x.date.toIso8601String().split('T').first}', x, [x.invoiceNumber, x.party?.fullName, x.notes]);
    }
    for (final x in data[4] as List<PurchaseModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.purchase, x.id, x.purchaseNumber, '${x.party?.fullName ?? ''} • ${x.date.toIso8601String().split('T').first}', x, [x.purchaseNumber, x.party?.fullName, x.notes]);
    }
    for (final x in data[5] as List<ReceiptVoucherModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.receiptVoucher, x.id, x.voucherNumber, '${x.partyName ?? x.party?.fullName ?? ''} • ${x.amount}', x, [x.voucherNumber, x.partyName, x.party?.fullName, x.referenceNumber, x.notes]);
    }
    for (final x in data[6] as List<PaymentVoucherModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.paymentVoucher, x.id, x.voucherNumber, '${x.partyName ?? x.party?.fullName ?? ''} • ${x.amount}', x, [x.voucherNumber, x.partyName, x.party?.fullName, x.referenceNumber, x.notes]);
    }
    for (final x in data[7] as List<JournalEntryModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.journal, x.id, 'قيد #${x.entryNumber ?? ''}', x.description, x, [x.entryNumber?.toString(), x.description, x.reference]);
    }
    for (final x in data[9] as List<AccountModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: null, recordBranchId: null)) continue;
      add(GlobalSearchKind.account, x.id, x.nameAr.isNotEmpty ? x.nameAr : x.name,
          x.code + ' • ' + x.type, x, [x.code, x.name, x.nameAr]);
    }
    for (final x in data[10] as List<CashBoxModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.cashBox, x.id, x.displayName, x.code, x,
          [x.code, x.name, x.nameAr, x.description]);
    }
    for (final x in data[11] as List<CostCenterModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.costCenter, x.id, x.displayName,
          x.code + ' • ' + (x.costCenterType ?? ''), x,
          [x.code, x.name, x.nameAr, x.description, x.managerName]);
    }
    for (final x in data[12] as List<WarehouseModel>) {
      if (x.companyId != companyId) continue;
      if (branchId != null && x.branchId != null && x.branchId != branchId) continue;
      add(GlobalSearchKind.warehouse, x.id, x.displayName, x.code, x,
          [x.code, x.name, x.address, x.managerName, x.phone]);
    }
    for (final x in data[13] as List<StockMovementModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.stockMovement, x.id, x.movementNumber,
          (x.product?.displayName ?? '') + ' • ' + (x.warehouse?.name ?? ''),
          x, [x.movementNumber, x.product?.displayName, x.warehouse?.name,
              x.referenceType, x.referenceId, x.notes]);
    }
    for (final x in data[14] as List<SalesReturnModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.salesReturn, x.id, x.returnNumber,
          (x.party?.fullName ?? '') + ' • ' + x.returnDate.toIso8601String().split('T').first,
          x, [x.returnNumber, x.party?.fullName, x.reason]);
    }
    for (final x in data[15] as List<PurchaseReturnModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.purchaseReturn, x.id, x.returnNumber,
          (x.party?.fullName ?? '') + ' • ' + x.returnDate.toIso8601String().split('T').first,
          x, [x.returnNumber, x.party?.fullName, x.reason]);
    }
    for (final x in data[8] as List<EmployeeModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.employee, x.id, x.displayName,
          '${x.code} • ${x.jobTitle ?? x.department ?? ''}', x,
          [x.code, x.fullName, x.jobTitle, x.department, x.notes, x.email, x.phone, x.mobile]);
    }
    return results.take(100).toList(growable: false);
  }
}
