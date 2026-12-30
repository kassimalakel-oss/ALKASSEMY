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
import '../models/pos_session_model.dart';
import '../models/pos_transaction_model.dart';
import '../models/cash_box_transaction_model.dart';
import '../models/branch_model.dart';
import '../models/fiscal_period_model.dart';
import '../models/notification_model.dart';
import '../models/audit_log_model.dart';
import '../models/user_model.dart';
import '../models/role_model.dart';
import '../models/employee_advance_model.dart';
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
import '../services/pos_service.dart';
import '../services/pos_transaction_service.dart';
import '../services/cash_box_transaction_service.dart';
import '../services/period_service.dart';
import '../services/notification_service.dart';
import '../services/audit_log_service.dart';
import '../services/user_service.dart';
import '../services/role_service.dart';
import '../services/employee_advance_service.dart';

enum GlobalSearchKind { product, customer, supplier, employee, account, cashBox, costCenter, warehouse, stockMovement, salesReturn, purchaseReturn, salesInvoice, purchase, receiptVoucher, paymentVoucher, journal, posSession, posTransaction, cashBoxTransaction, branch, fiscalPeriod, notification, auditLog, user, role, employeeAdvance, report }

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
    const latinMarks = {'á':'a','à':'a','â':'a','ä':'a','ã':'a','å':'a','é':'e','è':'e','ê':'e','ë':'e','í':'i','ì':'i','î':'i','ï':'i','ó':'o','ò':'o','ô':'o','ö':'o','õ':'o','ú':'u','ù':'u','û':'u','ü':'u','ç':'c','ñ':'n','œ':'oe','æ':'ae'};
    latinMarks.forEach((from, to) { text = text.replaceAll(from, to); });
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
  final PosService _pos = PosService();
  final PosTransactionService _posTransactions = PosTransactionService();
  final CashBoxTransactionService _cashBoxTransactions = CashBoxTransactionService();
  final PeriodService _periods = PeriodService();
  final NotificationService _notifications = NotificationService();
  final AuditLogService _auditLogs = AuditLogService();
  final UserService _users = UserService();
  final RoleService _roles = RoleService();
  final EmployeeAdvanceService _employeeAdvances = EmployeeAdvanceService();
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

  Future<List<GlobalSearchResult>> search(String rawQuery, {String localeCode = 'ar'}) async {
    final query = rawQuery.trim();
    if (query.length < 2) return const [];
    final companyId = await authService.getCurrentCompanyId();
    if (companyId == null || companyId.isEmpty) return const [];
    final branchId = authService.currentBranchId;

    // Each service owns its online/offline retrieval and cache contract.
    // Search never broadens a user's module permissions. A category is
    // queried only when its corresponding view permission is present.
    final permissionFingerprint = (authService.userPermissions ?? const <String>[]).toList()..sort();
    final branchFingerprint = authService.userBranches.map((branch) => branch.id ?? '').where((id) => id.isNotEmpty).toList()..sort();
    final scopeKey = '${authService.currentUserId ?? ''}|$companyId|${branchId ?? ''}|${branchFingerprint.join(',')}|${permissionFingerprint.join(',')}';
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
      authService.hasPermission('pos.view')
          ? _pos.getSessions(companyId: companyId, limit: 100, offset: 0, branchId: branchId)
          : Future.value(<PosSessionModel>[]),
      authService.hasPermission('pos.view')
          ? _posTransactions.getRecentTransactions(companyId, limit: 100)
          : Future.value(<PosTransactionModel>[]),
      authService.hasPermission('cash_boxes.view')
          ? _cashBoxTransactions.getTransactions(companyId: companyId, limit: 100)
          : Future.value(<CashBoxTransactionModel>[]),
      Future.value(<BranchModel>[
        if (authService.hasPermission('settings.manage_company')) ...authService.userBranches,
        if (authService.hasPermission('settings.manage_company') && authService.currentBranch != null &&
            !authService.userBranches.any((b) => b.id == authService.currentBranch!.id)) authService.currentBranch!,
      ]),
      authService.hasPermission('accounts.view')
          ? _periods.getPeriods(companyId)
          : Future.value(<FiscalPeriodModel>[]),
      _notifications.getUserNotifications(limit: 100, companyId: companyId),
      authService.hasPermission('settings.view_audit_logs')
          ? _auditLogs.getAuditLogs(companyId)
          : Future.value(<AuditLogModel>[]),
      authService.hasPermission('users.view')
          ? _users.getUsers(companyId)
          : Future.value(<UserProfileModel>[]),
      authService.hasPermission('settings.manage_roles')
          ? _roles.getRoles(companyId)
          : Future.value(<RoleModel>[]),
      authService.hasPermission('employees.view')
          ? _employeeAdvances.getCompanyEmployeeAdvances(companyId)
          : Future.value(<EmployeeAdvanceModel>[]),
      ]);
      _cachedData = data;
      _cachedDataScope = scopeKey;
      _cachedDataAt = DateTime.now();
    }

    final results = <GlobalSearchResult>[];
    // Reports are discoverable by name and common Arabic/English aliases.
    const reports = <({
      String key,
      Map<String, String> titles,
      Map<String, String> descriptions,
      List<String> terms,
    })>[
      (key:'trial_balance',titles:{'ar':'ميزان المراجعة','en':'Trial Balance','fr':'Balance de vérification','es':'Balance de comprobación'},descriptions:{'ar':'الأرصدة المدينة والدائنة','en':'Debit and credit balances','fr':'Soldes débiteurs et créditeurs','es':'Saldos deudores y acreedores'},terms:['trial balance','ميزان','مراجعة']),
      (key:'general_ledger',titles:{'ar':'دفتر الأستاذ العام','en':'General Ledger','fr':'Grand livre','es':'Libro mayor'},descriptions:{'ar':'حركة الحسابات ودفتر الأستاذ','en':'Account transactions and ledger','fr':'Mouvements des comptes et grand livre','es':'Movimientos de cuentas y libro mayor'},terms:['general ledger','دفتر الاستاذ','ledger']),
      (key:'account_statement',titles:{'ar':'كشف حساب','en':'Account Statement','fr':'Relevé de compte','es':'Estado de cuenta'},descriptions:{'ar':'كشف حساب الحسابات','en':'Detailed account activity','fr':'Détail des mouvements du compte','es':'Detalle de movimientos de la cuenta'},terms:['account statement','كشف الحساب']),
      (key:'balance_sheet',titles:{'ar':'الميزانية العمومية','en':'Balance Sheet','fr':'Bilan','es':'Balance general'},descriptions:{'ar':'الأصول والالتزامات وحقوق الملكية','en':'Assets, liabilities and equity','fr':'Actifs, passifs et capitaux propres','es':'Activos, pasivos y patrimonio'},terms:['balance sheet','الميزانيه']),
      (key:'income_statement',titles:{'ar':'قائمة الدخل','en':'Income Statement','fr':'Compte de résultat','es':'Estado de resultados'},descriptions:{'ar':'الإيرادات والمصروفات وصافي الربح','en':'Revenue, expenses and net profit','fr':'Produits, charges et résultat net','es':'Ingresos, gastos y beneficio neto'},terms:['income statement','الارباح والخسائر']),
      (key:'cash_flow',titles:{'ar':'التدفقات النقدية','en':'Cash Flow Statement','fr':'Tableau des flux de trésorerie','es':'Estado de flujo de efectivo'},descriptions:{'ar':'حركة التدفقات النقدية','en':'Cash inflows and outflows','fr':'Entrées et sorties de trésorerie','es':'Entradas y salidas de efectivo'},terms:['cash flow','التدفق النقدي']),
      (key:'retained_earnings',titles:{'ar':'الأرباح المحتجزة','en':'Retained Earnings','fr':'Bénéfices non distribués','es':'Ganancias retenidas'},descriptions:{'ar':'تقرير الأرباح المحتجزة','en':'Retained earnings report','fr':'Rapport sur les bénéfices non distribués','es':'Informe de ganancias retenidas'},terms:['retained earnings']),
      (key:'sales_report',titles:{'ar':'تقرير المبيعات','en':'Sales Report','fr':'Rapport des ventes','es':'Informe de ventas'},descriptions:{'ar':'تحليل فواتير المبيعات','en':'Sales invoice analysis','fr':'Analyse des factures de vente','es':'Análisis de facturas de venta'},terms:['sales report','المبيعات']),
      (key:'purchase_report',titles:{'ar':'تقرير المشتريات','en':'Purchase Report','fr':'Rapport des achats','es':'Informe de compras'},descriptions:{'ar':'تحليل فواتير المشتريات','en':'Purchase invoice analysis','fr':'Analyse des factures d’achat','es':'Análisis de facturas de compra'},terms:['purchase report','المشتريات']),
      (key:'sales_returns',titles:{'ar':'تقرير مرتجعات المبيعات','en':'Sales Returns Report','fr':'Rapport des retours de vente','es':'Informe de devoluciones de ventas'},descriptions:{'ar':'حركة مرتجعات المبيعات','en':'Sales return activity','fr':'Mouvements des retours de vente','es':'Movimientos de devoluciones de venta'},terms:['sales returns','مردودات المبيعات']),
      (key:'party_statements',titles:{'ar':'كشوف حسابات الأطراف','en':'Party Statements','fr':'Relevés des tiers','es':'Estados de terceros'},descriptions:{'ar':'كشوف العملاء والموردين','en':'Customer and supplier statements','fr':'Relevés clients et fournisseurs','es':'Estados de clientes y proveedores'},terms:['party statements','كشوف الاطراف','كشف عميل','كشف مورد']),
      (key:'warehouse_inventory',titles:{'ar':'جرد المخازن','en':'Warehouse Inventory','fr':'Inventaire des entrepôts','es':'Inventario de almacenes'},descriptions:{'ar':'أرصدة الأصناف حسب المخزن','en':'Product balances by warehouse','fr':'Soldes des articles par entrepôt','es':'Existencias por almacén'},terms:['warehouse inventory','جرد المخزن','رصيد المخزون']),
      (key:'stock_card',titles:{'ar':'بطاقة حركة الصنف','en':'Stock Card','fr':'Fiche de stock','es':'Tarjeta de existencias'},descriptions:{'ar':'تفاصيل حركة الصنف بالمخزن','en':'Item movement history','fr':'Historique des mouvements d’article','es':'Historial de movimientos del artículo'},terms:['stock card','بطاقة المخزون','حركة صنف']),
      (key:'warehouse_valuation',titles:{'ar':'تقييم المخزون','en':'Warehouse Valuation','fr':'Valorisation des stocks','es':'Valoración de inventario'},descriptions:{'ar':'القيمة المالية للمخزون','en':'Financial value of inventory','fr':'Valeur financière des stocks','es':'Valor financiero del inventario'},terms:['warehouse valuation','قيمة المخزون']),
    ];
    if (authService.hasPermission('reports.view')) {
      for (final report in reports) {
        if (_matches(query, [...report.titles.values, ...report.descriptions.values, ...report.terms])) {
          results.add(GlobalSearchResult(kind: GlobalSearchKind.report, id: report.key,
            title: report.titles[localeCode] ?? report.titles['en']!,
            subtitle: report.descriptions[localeCode] ?? report.descriptions['en']!,
            value: report.key, routeKey: report.key));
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
          '${x.code} • ${x.type}', x, [x.code, x.name, x.nameAr]);
    }
    for (final x in data[10] as List<CashBoxModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.cashBox, x.id, x.displayName, x.code, x,
          [x.code, x.name, x.nameAr, x.description]);
    }
    for (final x in data[11] as List<CostCenterModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.costCenter, x.id, x.displayName,
          '${x.code} • ${x.costCenterType ?? ''}', x,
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
          '${x.product?.displayName ?? ''} • ${x.warehouse?.name ?? ''}',
          x, [x.movementNumber, x.product?.displayName, x.warehouse?.name,
              x.referenceType, x.referenceId, x.notes]);
    }
    for (final x in data[14] as List<SalesReturnModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.salesReturn, x.id, x.returnNumber,
          '${x.party?.fullName ?? ''} • ${x.returnDate.toIso8601String().split('T').first}',
          x, [x.returnNumber, x.party?.fullName, x.reason]);
    }
    for (final x in data[15] as List<PurchaseReturnModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.purchaseReturn, x.id, x.returnNumber,
          '${x.party?.fullName ?? ''} • ${x.returnDate.toIso8601String().split('T').first}',
          x, [x.returnNumber, x.party?.fullName, x.reason]);
    }
    final cashBoxesById = <String, CashBoxModel>{
      for (final box in data[10] as List<CashBoxModel>) if (box.id != null) box.id!: box,
    };
    for (final x in data[16] as List<PosSessionModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.posSession, x.id, x.sessionNumber,
          '${x.cashierName ?? ''} • ${x.warehouseName ?? ''} • ${x.status}', x,
          [x.sessionNumber, x.cashierName, x.warehouseName, x.branchName, x.status, x.notes, x.closingNotes, x.cashBoxName]);
    }
    for (final x in data[17] as List<PosTransactionModel>) {
      if (!GlobalSearchScope.allows(companyId: companyId, recordCompanyId: x.companyId, selectedBranchId: branchId, recordBranchId: x.branchId)) continue;
      add(GlobalSearchKind.posTransaction, x.id, x.transactionNumber,
          '${x.customerName ?? ''} • ${x.totalAmount}', x,
          [x.transactionNumber, x.customerName, x.notes, x.paymentMethod, x.paymentStatus, x.invoiceId, ...x.items.map((item) => item.productName)]);
    }
    for (final x in data[18] as List<CashBoxTransactionModel>) {
      final box = cashBoxesById[x.cashBoxId];
      if (box == null || box.companyId != companyId) continue;
      if (branchId != null && box.branchId != branchId) continue;
      add(GlobalSearchKind.cashBoxTransaction, x.id, x.referenceNumberDisplay ?? x.referenceNumber ?? x.id ?? '',
          '${x.cashBoxName ?? box.displayName} • ${x.transactionTypeName} • ${x.amount}', x,
          [x.referenceNumber, x.referenceNumberDisplay, x.description, x.notes, x.transactionType, x.transactionSource, x.createdByName, x.cashBoxName, x.cashBoxCode, x.journalEntryId]);
    }
    for (final x in data[19] as List<BranchModel>) {
      if (x.companyId != companyId || (branchId != null && x.id != branchId)) continue;
      add(GlobalSearchKind.branch, x.id, x.displayName, '${x.code} • ${x.city ?? ''}', x,
          [x.code, x.name, x.nameAr, x.address, x.city, x.phone, x.email, x.managerName]);
    }
    for (final x in data[20] as List<FiscalPeriodModel>) {
      if (x.companyId != companyId) continue;
      add(GlobalSearchKind.fiscalPeriod, x.id, x.periodName,
          '${x.year} • ${x.isClosed ? 'closed' : 'open'}', x,
          [x.periodName, x.year.toString(), x.periodNumber.toString(), x.periodType, x.isClosed ? 'closed مغلقة' : 'open مفتوحة']);
    }
    for (final x in data[21] as List<AppNotification>) {
      if (x.userId != authService.currentUserId || x.companyId != companyId) continue;
      add(GlobalSearchKind.notification, x.id, x.title, '${x.type} • ${x.message}', x,
          [x.title, x.message, x.type, x.data?.toString()]);
    }
    for (final x in data[22] as List<AuditLogModel>) {
      if (x.companyId != companyId) continue;
      add(GlobalSearchKind.auditLog, x.id, '${x.action} • ${x.tableName}',
          '${x.actorName ?? x.changedBy ?? ''} • ${x.changedAt.toIso8601String()}', x,
          [x.action, x.tableName, x.tableNameAr, x.recordId, x.actorName, x.changedBy, x.operationId, x.oldData?.toString(), x.newData?.toString()]);
    }
    for (final x in data[23] as List<UserProfileModel>) {
      if (x.companyId != null && x.companyId != companyId) continue;
      add(GlobalSearchKind.user, x.id, x.fullName,
          '${x.email} • ${x.roleDetails?.displayName ?? x.role ?? ''}', x,
          [x.fullName, x.email, x.phone, x.jobTitle, x.department, x.role, x.roleDetails?.displayName]);
    }
    final employeesById = <String, EmployeeModel>{
      for (final employee in data[8] as List<EmployeeModel>)
        if (employee.id != null) employee.id!: employee,
    };
    for (final x in data[24] as List<RoleModel>) {
      if (x.companyId != companyId) continue;
      add(GlobalSearchKind.role, x.id, x.displayName, x.description ?? x.name, x,
          [x.name, x.nameAr, x.description]);
    }
    for (final x in data[25] as List<EmployeeAdvanceModel>) {
      if (x.companyId != companyId || x.employeeId == null) continue;
      final employee = employeesById[x.employeeId!];
      if (employee == null) continue;
      add(GlobalSearchKind.employeeAdvance, x.id,
          '${employee.displayName} • ${x.type}',
          '${x.status} • ${x.remainingAmount}', employee,
          [employee.fullName, employee.code, x.employeeName, x.employeeCode,
           x.partyName, x.type, x.status, x.description, x.amount.toString(),
           x.remainingAmount.toString(), x.salesInvoiceId, x.journalEntryId,
           x.dueDate?.toIso8601String()]);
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
